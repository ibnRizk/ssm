import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/payments/order_payment.dart';
import 'package:ssm/features/payments/data/datasources/payments_remote_data_source.dart';
import 'package:ssm/features/payments/data/models/online_payment_model.dart';
import 'package:ssm/features/payments/data/repos/payments_repository_impl.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/payments/domain/repos/payments_repository.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_availability_cubit.dart';

import '../../helpers/fake_dio_consumer.dart';
import '../../helpers/fake_payments_repository.dart';

const String _url = 'https://checkout.moyasar.com/invoices/9f?lang=ar';

Map<String, dynamic> _body({
  Object? url = _url,
  Object? status = 'pending',
  Object? orderId = 100146,
}) => <String, dynamic>{
  'payment_id': '9f0c-uuid',
  'payment_url': url,
  'type': 'order',
  'id': 100146,
  'amount': '45.50',
  'currency': 'SAR',
  'status': status,
  'order_id': orderId,
};

void main() {
  group('OnlinePaymentModel.fromJson', () {
    test('reads the answer', () {
      expect(
        OnlinePaymentModel.fromJson(_body()).props,
        OnlinePayment(
          id: '9f0c-uuid',
          url: Uri.parse(_url),
          status: PaymentStatus.pending,
          amount: 45.5,
          orderId: 100146,
        ).props,
      );
    });

    test('reads it under `data` too', () {
      expect(
        OnlinePaymentModel.fromJson(<String, dynamic>{'data': _body()}).id,
        '9f0c-uuid',
      );
    });

    test('a store request has no order until it is paid', () {
      expect(OnlinePaymentModel.fromJson(_body(orderId: null)).orderId, isNull);
    });

    test('a link that is not https is dropped — cards are typed there', () {
      for (final Object? url in <Object?>[
        'http://checkout.moyasar.com/invoices/9f',
        'javascript:alert(1)',
        'not a link',
        '',
        null,
        7,
      ]) {
        expect(
          OnlinePaymentModel.fromJson(_body(url: url)).url,
          isNull,
          reason: '$url',
        );
      }
    });

    test('throws without a payment id: it could not be looked up', () {
      for (final dynamic json in <dynamic>[
        null,
        '<html>',
        <String, dynamic>{},
        _body()..remove('payment_id'),
      ]) {
        expect(
          () => OnlinePaymentModel.fromJson(json),
          throwsA(isA<ServerException>()),
          reason: '$json',
        );
      }
    });
  });

  test('a status the app does not know is pending, never paid or failed', () {
    for (final String? wire in <String?>[
      null,
      '',
      'initiated',
      'authorized',
      'on_hold',
      'refunded',
      'paid?',
    ]) {
      expect(
        PaymentStatus.fromWire(wire),
        PaymentStatus.pending,
        reason: '$wire',
      );
    }
  });

  group('PaymentsRepositoryImpl', () {
    late FakeDioConsumer consumer;
    late PaymentsRepositoryImpl repository;

    setUp(() {
      consumer = FakeDioConsumer(response: _body());
      repository = PaymentsRepositoryImpl(
        remote: PaymentsRemoteDataSourceImpl(consumer: consumer),
      );
    });

    test('asks for a link with the type, the id and the way back — and '
        'never an amount', () async {
      const Map<PaymentSubject, String> wire = <PaymentSubject, String>{
        PaymentSubject.order: 'order',
        PaymentSubject.storeRequest: 'store_request',
        PaymentSubject.parcel: 'parcel',
        PaymentSubject.subscription: 'subscription',
      };
      for (final PaymentSubject subject in PaymentSubject.values) {
        await repository.createPayment(
          PaymentRequest(subject: subject, id: 12),
        );

        expect(consumer.lastVerb, 'POST');
        expect(consumer.lastPath, '/api/v1/customer/payments/moyasar');
        expect(consumer.lastBody, <String, dynamic>{
          'type': wire[subject],
          'id': 12,
          'callback': 'ssmapp://payment',
        });
      }
    });

    test('asks for the status by payment id', () async {
      await repository.getPayment('9f0c-uuid');

      expect(consumer.lastVerb, 'GET');
      expect(
        consumer.lastPath,
        '/api/v1/customer/payments/moyasar/9f0c-uuid',
      );
    });

    test('an odd payment id cannot change the path', () async {
      await repository.getPayment('../orders?x=1');

      expect(
        consumer.lastPath,
        '/api/v1/customer/payments/moyasar/..%2Forders%3Fx%3D1',
      );
    });

    test('keeps the error code to branch on', () async {
      consumer.error = const ServerException(
        message: 'Not payable',
        code: PaymentErrorCode.notPayable,
      );

      expect(
        await repository.createPayment(
          const PaymentRequest(subject: PaymentSubject.order, id: 1),
        ),
        const Left<Failure, OnlinePayment>(
          ServerFailure(
            message: 'Not payable',
            code: PaymentErrorCode.notPayable,
          ),
        ),
      );
    });

    test('a lost connection is a failure, not a throw', () async {
      consumer.error = const InternetConnectionException();

      expect(
        (await repository.getPayment('1')).fold((Failure f) => f, (_) => null),
        isA<NetworkFailure>(),
      );
    });

    test('online payment is off only when the admin switched it off', () async {
      for (final (dynamic flag, bool enabled) in <(dynamic, bool)>[
        (false, false),
        (0, false),
        (true, true),
        (1, true),
        (null, true),
      ]) {
        consumer.response = <String, dynamic>{'digital_payment': flag};

        expect(
          await repository.isOnlinePaymentEnabled(),
          Right<Failure, bool>(enabled),
          reason: '$flag',
        );
      }
      expect(consumer.lastPath, '/api/v1/config');
    });
  });

  group('PaymentAvailabilityCubit', () {
    Future<bool> loaded(Either<Failure, bool> enabled) async {
      final PaymentAvailabilityCubit cubit = PaymentAvailabilityCubit(
        repository: FakePaymentsRepository()..enabled = enabled,
      );
      addTearDown(cubit.close);
      expect(cubit.state, isFalse);
      await cubit.load();
      return cubit.state;
    }

    test('offers online payment when it is on', () async {
      expect(await loaded(const Right<Failure, bool>(true)), isTrue);
    });

    test('hides it when it is off', () async {
      expect(await loaded(const Right<Failure, bool>(false)), isFalse);
    });

    test('an unreadable switch leaves it to the server', () async {
      expect(
        await loaded(const Left<Failure, bool>(NetworkFailure())),
        isTrue,
      );
    });
  });

  group('OrderPaymentWire.awaitsOnlinePayment', () {
    bool awaits(String? method, String? status) =>
        OrderPaymentWire.awaitsOnlinePayment(method: method, status: status);

    test('an online order the server calls unpaid', () {
      expect(awaits('digital_payment', 'unpaid'), isTrue);
      expect(awaits('digital_payment', 'pending'), isTrue);
    });

    test('never cash, paid, or an order whose status is missing', () {
      expect(awaits('cash_on_delivery', 'unpaid'), isFalse);
      expect(awaits('digital_payment', 'paid'), isFalse);
      expect(awaits('digital_payment', null), isFalse);
      expect(awaits(null, 'unpaid'), isFalse);
    });
  });
}
