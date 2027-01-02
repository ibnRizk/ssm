import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/payments/domain/repos/payments_repository.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_cubit.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_state.dart';

import '../../helpers/fake_payments_repository.dart';

OnlinePayment _payment(
  PaymentStatus status, {
  String id = 'pay-1',
  int? orderId,
  bool link = true,
}) => OnlinePayment(
  id: id,
  url: link ? Uri.parse('https://checkout.moyasar.com/$id') : null,
  status: status,
  amount: 45.5,
  orderId: orderId,
);

final OnlinePayment _pending = _payment(PaymentStatus.pending);
final OnlinePayment _paid = _payment(PaymentStatus.paid, orderId: 100);
final OnlinePayment _failed = _payment(PaymentStatus.failed);

Either<Failure, OnlinePayment> _ok(OnlinePayment payment) =>
    Right<Failure, OnlinePayment>(payment);

Either<Failure, OnlinePayment> _error(Failure failure) =>
    Left<Failure, OnlinePayment>(failure);

const ServerFailure _notPayable = ServerFailure(
  code: PaymentErrorCode.notPayable,
);

void main() {
  late FakePaymentsRepository repository;
  late List<Duration> waits;
  late PaymentCubit cubit;

  PaymentCubit build([PaymentSubject subject = PaymentSubject.parcel]) {
    final PaymentCubit cubit = PaymentCubit(
      request: PaymentRequest(subject: subject, id: 12),
      repository: repository,
      wait: (Duration duration) async => waits.add(duration),
    );
    addTearDown(cubit.close);
    return cubit;
  }

  setUp(() {
    repository = FakePaymentsRepository()
      ..created = <Either<Failure, OnlinePayment>>[_ok(_pending)]
      ..statuses = <Either<Failure, OnlinePayment>>[_ok(_pending)];
    waits = <Duration>[];
    cubit = build();
  });

  group('start', () {
    test('opens the page the server answers', () async {
      await cubit.start();

      expect(cubit.state, PaymentOpen(_pending));
    });

    test('a double call asks for one link', () async {
      await Future.wait(<Future<void>>[cubit.start(), cubit.start()]);

      expect(repository.createRequests, hasLength(1));
    });

    test('something already paid skips the page', () async {
      repository.created = <Either<Failure, OnlinePayment>>[_ok(_paid)];

      await cubit.start();

      expect(cubit.state, PaymentPaid(_paid));
    });

    test('an answer without a secure link is a failure to start', () async {
      repository.created = <Either<Failure, OnlinePayment>>[
        _ok(_payment(PaymentStatus.pending, link: false)),
      ];

      await cubit.start();

      expect(cubit.state, isA<PaymentStartFailed>());
    });

    test('each refusal ends as what it is', () async {
      for (final (Failure failure, PaymentOutcome outcome, bool canRetry)
          in <(Failure, PaymentOutcome, bool)>[
            (_notPayable, PaymentOutcome.notPayable, false),
            (
              const ServerFailure(code: PaymentErrorCode.unavailable),
              PaymentOutcome.unavailable,
              false,
            ),
            (
              const ServerFailure(code: PaymentErrorCode.gatewayError),
              PaymentOutcome.notPaid,
              true,
            ),
            (const NetworkFailure(), PaymentOutcome.notPaid, true),
          ]) {
        repository.created = <Either<Failure, OnlinePayment>>[_error(failure)];
        final PaymentCubit cubit = build();

        await cubit.start();

        final PaymentStartFailed state = cubit.state as PaymentStartFailed;
        expect(state.result.outcome, outcome, reason: '$failure');
        expect(state.canRetry, canRetry, reason: '$failure');
      }
    });

    test('a gateway error can be tried again', () async {
      repository.created = <Either<Failure, OnlinePayment>>[
        _error(const ServerFailure(code: PaymentErrorCode.gatewayError)),
        _ok(_pending),
      ];
      await cubit.start();

      await cubit.start();

      expect(cubit.state, PaymentOpen(_pending));
    });

    test('"not payable" is not asked again', () async {
      repository.created = <Either<Failure, OnlinePayment>>[
        _error(_notPayable),
      ];
      await cubit.start();

      await cubit.start();

      expect(repository.createRequests, hasLength(1));
    });
  });

  group('onReturned', () {
    test('the server decides, whatever the link said', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_failed)];
      await cubit.start();

      await cubit.onReturned();

      expect(cubit.state, PaymentFailed(_failed));
    });

    test('paid carries the order a store request became', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_paid)];
      await cubit.start();

      await cubit.onReturned();

      expect(
        cubit.state.result,
        const PaymentResult(PaymentOutcome.paid, orderId: 100),
      );
    });

    test('keeps asking, every few seconds, while it is pending', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[
        _ok(_pending),
        _ok(_pending),
        _ok(_paid),
      ];
      await cubit.start();

      await cubit.onReturned();

      expect(cubit.state, PaymentPaid(_paid));
      expect(waits, <Duration>[
        PaymentCubit.checkInterval,
        PaymentCubit.checkInterval,
      ]);
    });

    test('a dropped connection while asking is not a failed payment', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[
        _error(const NetworkFailure()),
        _ok(_paid),
      ];
      await cubit.start();

      await cubit.onReturned();

      expect(cubit.state, PaymentPaid(_paid));
    });

    test('still pending after every check is unconfirmed, not failed', () async {
      await cubit.start();

      await cubit.onReturned();

      expect(repository.statusRequests, hasLength(PaymentCubit.maxChecks));
      expect(cubit.state.result.outcome, PaymentOutcome.unconfirmed);
    });

    test('a second redirect does not start a second round', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_paid)];
      await cubit.start();

      await Future.wait(<Future<void>>[
        cubit.onReturned(),
        cubit.onReturned(),
      ]);

      expect(repository.statusRequests, hasLength(1));
    });

    test('a closed screen stops asking', () async {
      repository.statusGate = Completer<void>();
      await cubit.start();
      final Future<void> verifying = cubit.onReturned();
      await cubit.close();

      repository.statusGate!.complete();
      await verifying;

      expect(repository.statusRequests, hasLength(1));
    });
  });

  test('checkAgain finds a payment that arrived late', () async {
    await cubit.start();
    await cubit.onReturned();
    repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_paid)];

    await cubit.checkAgain();

    expect(cubit.state, PaymentPaid(_paid));
  });

  group('after a failed payment', () {
    Future<void> fail(PaymentCubit cubit) async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_failed)];
      await cubit.start();
      await cubit.onReturned();
    }

    test('a parcel, subscription or quote gets a new link', () async {
      for (final PaymentSubject subject in <PaymentSubject>[
        PaymentSubject.parcel,
        PaymentSubject.subscription,
        PaymentSubject.storeRequest,
      ]) {
        final PaymentCubit cubit = build(subject);
        await fail(cubit);

        await cubit.start();

        expect(cubit.state, isA<PaymentOpen>(), reason: '$subject');
      }
    });

    test('an order does not: the server cancelled it', () async {
      final PaymentCubit cubit = build(PaymentSubject.order);
      await fail(cubit);

      await cubit.start();

      expect(cubit.state, PaymentFailed(_failed));
      expect(repository.createRequests, hasLength(1));
    });

    test('"not payable" then looks up the first link: it may have been '
        'paid after all', () async {
      repository.created = <Either<Failure, OnlinePayment>>[
        _ok(_pending),
        _error(_notPayable),
      ];
      await fail(cubit);
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_paid)];

      await cubit.start();

      expect(cubit.state, PaymentPaid(_paid));
    });
  });

  group('leave', () {
    test('a customer who paid and closed the page is told it is paid', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_paid)];
      await cubit.start();

      await cubit.leave();

      expect(cubit.state, PaymentPaid(_paid));
    });

    test('still unpaid: closes after one look', () async {
      await cubit.start();

      await cubit.leave();

      expect(cubit.state, const PaymentLeft());
      expect(repository.statusRequests, hasLength(1));
    });

    test('offline, nobody knows: unconfirmed', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[
        _error(const NetworkFailure()),
      ];
      await cubit.start();

      await cubit.leave();

      expect(cubit.state, PaymentUnconfirmed(_pending));
    });
  });

  group('checkWhileOpen', () {
    test('a payment finished in the bank app closes the page', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_paid)];
      await cubit.start();

      await cubit.checkWhileOpen();

      expect(cubit.state, PaymentPaid(_paid));
    });

    test('a payment the server gave up on closes it too', () async {
      repository.statuses = <Either<Failure, OnlinePayment>>[_ok(_failed)];
      await cubit.start();

      await cubit.checkWhileOpen();

      expect(cubit.state, PaymentFailed(_failed));
    });

    test('pending, or no answer, leaves the page up', () async {
      for (final Either<Failure, OnlinePayment> answer
          in <Either<Failure, OnlinePayment>>[
            _ok(_pending),
            _error(const NetworkFailure()),
          ]) {
        repository.statuses = <Either<Failure, OnlinePayment>>[answer];
        final PaymentCubit cubit = build();
        await cubit.start();

        await cubit.checkWhileOpen();

        expect(cubit.state, PaymentOpen(_pending), reason: '$answer');
      }
    });
  });
}
