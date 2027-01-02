import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ssm/core/api/app_interceptors.dart';
import 'package:ssm/core/api/dio_consumer.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/services/local_storage/app_secure_storage.dart';
import 'package:ssm/core/services/local_storage/app_shared_preferences.dart';
import 'package:ssm/features/c2c_parcels/data/datasources/c2c_parcels_remote_data_source.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_draft.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_quote.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_status.dart';
import 'package:ssm/features/checkout/data/datasources/checkout_remote_data_source.dart';
import 'package:ssm/features/checkout/data/models/requests/place_order_body.dart';
import 'package:ssm/features/checkout/domain/entities/order_request.dart';
import 'package:ssm/features/payments/data/datasources/payments_remote_data_source.dart';
import 'package:ssm/features/payments/data/repos/payments_repository_impl.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/payments/domain/payment_links.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_cubit.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_state.dart';
import 'package:ssm/features/store_requests/data/datasources/store_requests_remote_data_source.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/subscriptions/data/datasources/subscriptions_remote_data_source.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/fake_flutter_secure_storage.dart';
import '../../helpers/test_strings.dart';

/// The whole cycle over real HTTP: the app's own client, data sources and
/// [PaymentCubit] against a local server that follows `ssm-moyasar.md` —
/// our backend and Moyasar's page in one. The customer's tap on the page is
/// a request to it, and its redirect is what the web view would be sent to.
class _Backend {
  final HttpServer _server;
  final Map<String, Map<String, dynamic>> payments =
      <String, Map<String, dynamic>>{};

  /// `type:id` → awaiting | paid | failed.
  final Map<String, String> things = <String, String>{};
  final List<String> log = <String>[];

  bool switchedOff = false;
  bool gatewayDown = false;

  /// Status checks that answer "pending" before the truth, as when
  /// Moyasar's webhook is slow.
  int slowChecks = 0;

  /// Status checks whose connection is cut.
  int droppedChecks = 0;

  _Backend(this._server) {
    _server.listen(_handle);
  }

  static Future<_Backend> start() async =>
      _Backend(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  String get url => 'http://127.0.0.1:${_server.port}';

  Future<void> stop() => _server.close(force: true);

  int count(String line) => log.where((String l) => l == line).length;

  static const String _payments = '/api/v1/customer/payments/moyasar';

  Future<void> _handle(HttpRequest request) async {
    final String path = request.uri.path;
    final String call = '${request.method} $path';
    log.add(call);
    final String raw = await utf8.decodeStream(
      request.cast<List<int>>().handleError((_) {}),
    );
    if (path.startsWith('/moyasar/')) return _moyasar(request);
    if (request.headers.value('authorization') != 'Bearer customer-token') {
      return _answer(request, 401, _error('unauthenticated'));
    }
    final bool isJson =
        request.headers.contentType?.mimeType == 'application/json';
    final Map<String, dynamic> body = isJson && raw.isNotEmpty
        ? jsonDecode(raw) as Map<String, dynamic>
        : <String, dynamic>{};

    switch (call) {
      case 'POST /api/v1/customer/order/place':
        expect(body['payment_method'], 'digital_payment');
        things['order:100'] = 'awaiting';
        return _answer(request, 200, <String, dynamic>{
          'order_id': 100,
          'total_ammount': 45.5,
        });
      case 'POST /api/v1/customer/c2c-parcels':
        expect(raw, contains(RegExp('name="payment_method"[\\s\\S]*?online')));
        things['parcel:12'] = 'awaiting';
        return _answer(request, 201, <String, dynamic>{'data': _parcel()});
      case 'GET /api/v1/customer/c2c-parcels/12':
        return _answer(request, 200, <String, dynamic>{'data': _parcel()});
      case 'GET /api/v1/customer/store-requests/51':
        final bool paid = things['store_request:51'] == 'paid';
        return _answer(request, 200, <String, dynamic>{
          'store_request': <String, dynamic>{
            'id': 51,
            'status': paid ? 'accepted' : 'quoted',
            if (paid) 'order_id': 200,
          },
        });
      case 'POST $_payments':
        return _createPayment(request, body);
    }
    if (path.endsWith('/purchase-intent')) {
      things['subscription:77'] = 'awaiting';
      return _answer(request, 201, <String, dynamic>{
        'data': <String, dynamic>{'subscription_id': 77},
      });
    }
    if (call.startsWith('GET $_payments/')) {
      return _status(request, request.uri.pathSegments.last);
    }
    return _answer(request, 404, _error('not_found'));
  }

  Map<String, dynamic> _parcel() => <String, dynamic>{
    'id': 12,
    'reference': 'C2C-12',
    'viewer_role': 'sender',
    'status': things['parcel:12'] == 'paid' ? 'dispatching' : 'quoted',
    'status_version': 1,
    'payment_method': 'online',
  };

  Future<void> _createPayment(
    HttpRequest request,
    Map<String, dynamic> body,
  ) async {
    // The app sends what to pay for, never how much.
    expect(body.keys, unorderedEquals(<String>['type', 'id', 'callback']));
    expect(body['callback'], 'ssmapp://payment');
    if (switchedOff) {
      return _answer(request, 503, _error('online_payment_unavailable'));
    }
    if (gatewayDown) return _answer(request, 502, _error('gateway_error'));
    final String thing = '${body['type']}:${body['id']}';
    if (things[thing] != 'awaiting') {
      return _answer(request, 422, _error('not_payable'));
    }
    final Map<String, dynamic> payment = payments.values.firstWhere(
      (Map<String, dynamic> p) => p['thing'] == thing && p['status'] == 'pending',
      orElse: () {
        final String id = 'pay-${payments.length + 1}';
        return payments[id] = <String, dynamic>{
          'payment_id': id,
          // Moyasar's page is always https; the test opens it locally.
          'payment_url': 'https://checkout.moyasar.test/moyasar/$id',
          'type': body['type'],
          'id': body['id'],
          'amount': 45.5,
          'currency': 'SAR',
          'status': 'pending',
          'order_id': body['type'] == 'order' ? body['id'] : null,
          'thing': thing,
        };
      },
    );
    return _answer(request, 201, payment);
  }

  Future<void> _status(HttpRequest request, String id) async {
    if (droppedChecks > 0) {
      droppedChecks--;
      final Socket socket = await request.response.detachSocket(
        writeHeaders: false,
      );
      return socket.destroy();
    }
    final Map<String, dynamic>? payment = payments[id];
    if (payment == null) return _answer(request, 404, _error('not_found'));
    if (slowChecks > 0) {
      slowChecks--;
      return _answer(request, 200, <String, dynamic>{
        ...payment,
        'status': 'pending',
      });
    }
    return _answer(request, 200, payment);
  }

  /// `/moyasar/{id}?do=pay|decline|expire&say=paid`: what the customer does
  /// there, and — with `say` — a redirect that lies about it.
  Future<void> _moyasar(HttpRequest request) async {
    final Map<String, dynamic> payment =
        payments[request.uri.pathSegments.last]!;
    final String thing = payment['thing'] as String;
    final bool pays = request.uri.queryParameters['do'] == 'pay';
    payment['status'] = pays ? 'paid' : 'failed';
    if (pays) {
      things[thing] = 'paid';
      if (thing.startsWith('store_request')) payment['order_id'] = 200;
    } else if (thing.startsWith('order')) {
      things[thing] = 'failed';
    }
    final String said =
        request.uri.queryParameters['say'] ?? payment['status'] as String;
    request.response
      ..statusCode = 302
      ..headers.set(
        'location',
        '${PaymentLinks.callback}?status=$said'
        '&payment_id=${payment['payment_id']}',
      );
    await request.response.close();
  }

  static Map<String, dynamic> _error(String code) => <String, dynamic>{
    'errors': <Map<String, dynamic>>[
      <String, dynamic>{'code': code, 'message': code},
    ],
  };

  static Future<void> _answer(
    HttpRequest request,
    int status,
    Map<String, dynamic> body,
  ) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }
}

const OrderRequest _order = OrderRequest(
  storeId: 7,
  orderAmount: 45.5,
  distanceKm: 3,
  deliveryAddress: 'Olaya St 12, Riyadh',
  location: GeoPoint(latitude: 24.71, longitude: 46.68),
  zoneId: 2,
  paymentMethod: OrderPaymentMethod.online,
);

void main() {
  late _Backend backend;
  late DioConsumerImpl consumer;

  setUp(() async {
    installEnglishStrings();
    backend = await _Backend.start();
    dotenv.testLoad(fileInput: 'BASE_URL=${backend.url}');
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ServiceLocator.instance
      ..registerSingleton<AppSharedPreferences>(
        AppSharedPreferencesImpl(
          instance: await SharedPreferences.getInstance(),
        ),
      )
      ..registerSingleton<AppInterceptors>(AppInterceptors())
      ..registerSingleton<LogInterceptor>(LogInterceptor())
      ..registerSingleton<AppSecureStorage>(
        AppSecureStorageImpl(instance: FakeFlutterSecureStorage()),
      );
    await ServiceLocator.instance<AppSecureStorage>().saveAccessToken(
      'customer-token',
    );
    consumer = DioConsumerImpl(client: Dio());
  });

  tearDown(() async {
    await ServiceLocator.instance.reset();
    await backend.stop();
  });

  PaymentCubit pay(PaymentSubject subject, int id) {
    final PaymentCubit cubit = PaymentCubit(
      request: PaymentRequest(subject: subject, id: id),
      repository: PaymentsRepositoryImpl(
        remote: PaymentsRemoteDataSourceImpl(consumer: consumer),
      ),
      wait: (_) async {},
    );
    addTearDown(cubit.close);
    return cubit;
  }

  /// Does [what] on the open page and follows its redirect back.
  Future<void> onPage(PaymentCubit cubit, String what, {String? say}) async {
    final Uri page = (cubit.state as PaymentOpen).payment.url!;
    expect(PaymentLinks.isAllowed('$page'), isTrue);
    final Response<dynamic> response = await Dio().get<dynamic>(
      '${backend.url}${page.path}',
      queryParameters: <String, dynamic>{'do': what, 'say': ?say},
      options: Options(
        followRedirects: false,
        validateStatus: (int? status) => status == 302,
      ),
    );
    expect(PaymentLinks.isCallback(response.headers.value('location')), isTrue);
    await cubit.onReturned();
  }

  Future<int> placeOrder() async =>
      (await CheckoutRemoteDataSourceImpl(
        consumer: consumer,
      ).placeOrder(const PlaceOrderBody(_order), idempotencyKey: 'k1')).id;

  group('order', () {
    test('placed, paid, confirmed', () async {
      final PaymentCubit cubit = pay(PaymentSubject.order, await placeOrder());
      await cubit.start();

      await onPage(cubit, 'pay');

      expect(
        cubit.state.result,
        const PaymentResult(PaymentOutcome.paid, orderId: 100),
      );
      expect(backend.things['order:100'], 'paid');
    });

    test('a declined card cancels it; no second link is asked for', () async {
      final PaymentCubit cubit = pay(PaymentSubject.order, await placeOrder());
      await cubit.start();
      await onPage(cubit, 'decline');

      await cubit.start();

      expect(cubit.state, isA<PaymentFailed>());
      expect(
        backend.count('POST /api/v1/customer/payments/moyasar'),
        1,
      );
    });

    test('a redirect claiming "paid" is not believed', () async {
      final PaymentCubit cubit = pay(PaymentSubject.order, await placeOrder());
      await cubit.start();

      await onPage(cubit, 'decline', say: 'paid');

      expect(cubit.state, isA<PaymentFailed>());
    });

    test('a redirect claiming "failed" does not hide a paid order', () async {
      final PaymentCubit cubit = pay(PaymentSubject.order, await placeOrder());
      await cubit.start();

      await onPage(cubit, 'pay', say: 'failed');

      expect(cubit.state, isA<PaymentPaid>());
    });
  });

  test('store request: paid straight from the quote, never accepted', () async {
    backend.things['store_request:51'] = 'awaiting';
    final PaymentCubit cubit = pay(PaymentSubject.storeRequest, 51);
    await cubit.start();

    await onPage(cubit, 'pay');

    expect(cubit.state.result.orderId, 200);
    expect(backend.log.where((String l) => l.contains('accept')), isEmpty);
    expect(
      (await StoreRequestsRemoteDataSourceImpl(
        consumer: consumer,
      ).getRequest(51)).status,
      StoreRequestStatus.accepted,
    );
  });

  test('parcel: waits for the money, then goes to dispatch', () async {
    final C2cParcelsRemoteDataSourceImpl parcels =
        C2cParcelsRemoteDataSourceImpl(consumer: consumer);
    const GeoPoint point = GeoPoint(latitude: 24.71, longitude: 46.68);
    const C2cContact contact = C2cContact(
      name: 'Sara',
      phone: '+966500000001',
      address: 'Olaya St 12',
      location: point,
    );
    final C2cParcelDetails created = await parcels.createParcel(
      const C2cParcelDraft(
        request: C2cQuoteRequest(
          sender: point,
          recipient: point,
          category: ParcelCategory.small,
          weightKg: 1,
          isFragile: false,
        ),
        sender: contact,
        recipient: contact,
        photos: <C2cParcelPhoto>[],
        paymentMethod: C2cPaymentMethod.online,
        prohibitedItemsAcknowledged: true,
      ),
      idempotencyKey: 'k1',
    );
    expect(created.awaitsOnlinePayment, isTrue);
    final PaymentCubit cubit = pay(PaymentSubject.parcel, created.id);
    await cubit.start();

    await onPage(cubit, 'pay');

    final C2cParcelDetails after = await parcels.getParcelDetails(12);
    expect(after.status, C2cParcelStatus.dispatching);
    expect(after.awaitsOnlinePayment, isFalse);
  });

  test('subscription: a declined card, then another try that works', () async {
    final int? id = await SubscriptionsRemoteDataSourceImpl(
      consumer: consumer,
    ).createPurchaseIntent(5);
    final PaymentCubit cubit = pay(PaymentSubject.subscription, id!);
    await cubit.start();
    await onPage(cubit, 'decline');
    expect(cubit.state, isA<PaymentFailed>());

    await cubit.start();
    await onPage(cubit, 'pay');

    expect(cubit.state, isA<PaymentPaid>());
    expect(backend.things['subscription:77'], 'paid');
  });

  group('when things go wrong', () {
    setUp(() => backend.things['subscription:77'] = 'awaiting');

    test('opening it again gets the same payment, not a second one', () async {
      await pay(PaymentSubject.subscription, 77).start();
      await pay(PaymentSubject.subscription, 77).start();

      expect(backend.payments, hasLength(1));
    });

    test('a slow webhook is waited for', () async {
      backend.slowChecks = 3;
      final PaymentCubit cubit = pay(PaymentSubject.subscription, 77);
      await cubit.start();

      await onPage(cubit, 'pay');

      expect(cubit.state, isA<PaymentPaid>());
    });

    test('the connection drops right after paying', () async {
      backend.droppedChecks = 2;
      final PaymentCubit cubit = pay(PaymentSubject.subscription, 77);
      await cubit.start();

      await onPage(cubit, 'pay');

      expect(cubit.state, isA<PaymentPaid>());
    });

    test('the connection stays down: unconfirmed, then found paid', () async {
      backend.droppedChecks = PaymentCubit.maxChecks;
      final PaymentCubit cubit = pay(PaymentSubject.subscription, 77);
      await cubit.start();
      await onPage(cubit, 'pay');
      expect(cubit.state.result.outcome, PaymentOutcome.unconfirmed);

      await cubit.checkAgain();

      expect(cubit.state, isA<PaymentPaid>());
    });

    test('paying for it twice is refused', () async {
      final PaymentCubit first = pay(PaymentSubject.subscription, 77);
      await first.start();
      await onPage(first, 'pay');
      final PaymentCubit second = pay(PaymentSubject.subscription, 77);

      await second.start();

      expect(second.state.result.outcome, PaymentOutcome.notPayable);
      expect(backend.payments, hasLength(1));
    });

    test('switched off in the admin panel (503)', () async {
      backend.switchedOff = true;
      final PaymentCubit cubit = pay(PaymentSubject.subscription, 77);

      await cubit.start();

      expect(cubit.state.result.outcome, PaymentOutcome.unavailable);
    });

    test('Moyasar down (502), then back', () async {
      backend.gatewayDown = true;
      final PaymentCubit cubit = pay(PaymentSubject.subscription, 77);
      await cubit.start();
      expect((cubit.state as PaymentStartFailed).isGatewayError, isTrue);
      backend.gatewayDown = false;

      await cubit.start();

      expect(cubit.state, isA<PaymentOpen>());
    });

    test('the server itself is unreachable', () async {
      await backend.stop();
      final PaymentCubit cubit = pay(PaymentSubject.subscription, 77);

      await cubit.start();

      final PaymentStartFailed failed = cubit.state as PaymentStartFailed;
      expect(failed.failure, isA<NetworkFailure>());
      expect(failed.canRetry, isTrue);
    });
  });
}
