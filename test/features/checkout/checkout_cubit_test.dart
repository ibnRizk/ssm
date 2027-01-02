import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_repository.dart';
import 'package:ssm/core/delivery/delivery_point_status.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/location_repository.dart';
import 'package:ssm/features/cart/domain/entities/cart.dart';
import 'package:ssm/features/checkout/domain/entities/order_quote.dart';
import 'package:ssm/features/checkout/domain/entities/order_request.dart';
import 'package:ssm/features/checkout/domain/repos/checkout_repository.dart';
import 'package:ssm/features/checkout/presentation/cubit/checkout_cubit.dart';
import 'package:ssm/features/checkout/presentation/cubit/checkout_state.dart';
import 'package:ssm/features/checkout/presentation/utils/checkout_messages.dart';

import '../../helpers/test_strings.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

class _FakeLocationRepository implements LocationRepository {
  Either<Failure, GeoPoint> answer = const Right<Failure, GeoPoint>(_gpsPoint);
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<Either<Failure, GeoPoint>> getCurrentLocation() async {
    calls++;
    await gate?.future;
    return answer;
  }
}

class _FakeDeliveryPointRepository implements DeliveryPointRepository {
  Either<Failure, DeliveryPoint> answer =
      const Right<Failure, DeliveryPoint>(_dp);
  Completer<void>? gate;
  final List<({int storeId, GeoPoint point})> calls =
      <({int storeId, GeoPoint point})>[];

  @override
  Future<Either<Failure, DeliveryPoint>> check({
    required int storeId,
    required GeoPoint point,
  }) async {
    calls.add((storeId: storeId, point: point));
    await gate?.future;
    return answer;
  }
}

class _FakeCheckoutRepository implements CheckoutRepository {
  final List<QuoteRequest> quotes = <QuoteRequest>[];
  Either<Failure, OrderQuote> quoteAnswer =
      const Right<Failure, OrderQuote>(_quote);
  Completer<void>? quoteGate;

  final List<(OrderRequest, String)> placed = <(OrderRequest, String)>[];
  Completer<Either<Failure, PlacedOrder>> placeAnswer =
      Completer<Either<Failure, PlacedOrder>>();

  @override
  Future<Either<Failure, OrderQuote>> getQuote(QuoteRequest request) async {
    quotes.add(request);
    await quoteGate?.future;
    return quoteAnswer;
  }

  @override
  Future<Either<Failure, PlacedOrder>> placeOrder(
    OrderRequest request, {
    required String idempotencyKey,
  }) {
    placed.add((request, idempotencyKey));
    return placeAnswer.future;
  }

  void answerPlacement(Either<Failure, PlacedOrder> result) {
    final Completer<Either<Failure, PlacedOrder>> pending = placeAnswer;
    placeAnswer = Completer<Either<Failure, PlacedOrder>>();
    pending.complete(result);
  }
}

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

const GeoPoint _gpsPoint = GeoPoint(latitude: 24.71, longitude: 46.68);
const GeoPoint _pinPoint = GeoPoint(latitude: 24.75, longitude: 46.70);

const DeliveryPoint _dp = DeliveryPoint(
  storeId: 7,
  zoneId: 1,
  address: 'Olaya St 12, Riyadh',
  location: _gpsPoint,
  distanceKm: 2.5,
  deliveryCharge: 7,
  contactPersonName: 'Ahmed Ali',
  contactPersonNumber: '+966500000000',
);

const OrderQuote _quote = OrderQuote(
  subtotal: 40,
  deliveryCharge: 7,
  tax: 6.05,
  total: 53.05,
  currency: 'SAR',
);

final Cart _cart = Cart(const <CartLine>[
  CartLine(
    id: 1,
    itemId: 10,
    name: 'Burger',
    unitPrice: 20,
    quantity: 2,
    storeId: 7,
  ),
]);

final Cart _cartStore8 = Cart(const <CartLine>[
  CartLine(
    id: 2,
    itemId: 11,
    name: 'Pizza',
    unitPrice: 30,
    quantity: 1,
    storeId: 8,
  ),
]);

/// Bloc delivers stream events asynchronously via microtasks — let them arrive.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  late _FakeLocationRepository location;
  late _FakeDeliveryPointRepository delivery;
  late _FakeCheckoutRepository checkout;
  late CheckoutCubit cubit;
  late int keys;
  late List<CheckoutNotice> notices;
  late StreamSubscription<CheckoutState> subscription;

  setUp(() {
    location = _FakeLocationRepository();
    delivery = _FakeDeliveryPointRepository();
    checkout = _FakeCheckoutRepository();
    keys = 0;
    cubit = CheckoutCubit(
      checkoutRepository: checkout,
      deliveryPointRepository: delivery,
      locationRepository: location,
      newIdempotencyKey: () => 'key-${++keys}',
    );
    notices = <CheckoutNotice>[];
    subscription = cubit.stream.listen((CheckoutState state) {
      if (state.notice case final CheckoutNotice notice) notices.add(notice);
    });
  });

  tearDown(() async {
    await subscription.cancel();
    await cubit.close();
  });

  /// GPS fix → server check → quote complete; the standard happy path.
  Future<void> ready() => cubit.updateCart(_cart);

  group('payment method', () {
    test('is cash unless the customer picks online', () async {
      await ready();

      cubit.placeOrder(_cart);

      expect(
        checkout.placed.single.$1.paymentMethod,
        OrderPaymentMethod.cashOnDelivery,
      );
    });

    test('online goes out with the order', () async {
      await ready();
      cubit.setPaymentMethod(OrderPaymentMethod.online);

      cubit.placeOrder(_cart);

      expect(
        checkout.placed.single.$1.paymentMethod,
        OrderPaymentMethod.online,
      );
    });

    test('a free order is never sent to the payment page', () async {
      checkout.quoteAnswer = const Right<Failure, OrderQuote>(
        OrderQuote(
          subtotal: 40,
          deliveryCharge: 0,
          tax: 0,
          total: 0,
          currency: 'SAR',
        ),
      );
      await ready();

      cubit.setPaymentMethod(OrderPaymentMethod.online);

      expect(cubit.state.paysOnline, isFalse);
    });

    test('cannot change while the order is being placed', () async {
      await ready();
      cubit.placeOrder(_cart);

      cubit.setPaymentMethod(OrderPaymentMethod.online);

      expect(cubit.state.paysOnline, isFalse);
    });

    test('switching it after a lost answer is a new order, with a new key',
        () async {
      await ready();
      final Future<void> first = cubit.placeOrder(_cart);
      checkout.answerPlacement(
        const Left<Failure, PlacedOrder>(NetworkFailure()),
      );
      await first;
      cubit.setPaymentMethod(OrderPaymentMethod.online);

      cubit.placeOrder(_cart);

      expect(checkout.placed.first.$2, isNot(checkout.placed.last.$2));
    });
  });

  // -------------------------------------------------------------------------
  // Location (GPS path)
  // -------------------------------------------------------------------------

  group('location', () {
    test('first updateCart reads the GPS', () async {
      await cubit.updateCart(_cart);

      expect(location.calls, 1);
    });

    test('a second identical updateCart is ignored — no extra GPS or quote', () async {
      await cubit.updateCart(_cart);

      await cubit.updateCart(_cart);

      expect(location.calls, 1);
      expect(checkout.quotes, hasLength(1));
    });

    test('GPS fix is checked for the cart\'s store', () async {
      await cubit.updateCart(_cart);

      expect(delivery.calls.single.storeId, 7);
      expect(delivery.calls.single.point, _gpsPoint);
    });

    test(
      'successful GPS → check → quote leaves delivery ready and quote ready',
      () async {
        await cubit.updateCart(_cart);

        expect(cubit.state.delivery, isA<DeliveryPointReady>());
        expect(cubit.state.quote, isA<CheckoutQuoteReady>());
      },
    );

    test('GPS LocationFailure emits DeliveryPointFailed', () async {
      location.answer = const Left<Failure, GeoPoint>(
        LocationFailure(reason: LocationFailureReason.serviceDisabled),
      );

      await cubit.updateCart(_cart);

      expect(cubit.state.delivery, isA<DeliveryPointFailed>());
    });

    test('GPS LocationFailure sets quote to CheckoutQuoteUnavailable(noDeliveryLocation)', () async {
      location.answer = const Left<Failure, GeoPoint>(
        LocationFailure(reason: LocationFailureReason.permissionDenied),
      );

      await cubit.updateCart(_cart);

      expect(
        cubit.state.quote,
        const CheckoutQuoteUnavailable(CheckoutIssue.noDeliveryLocation),
      );
    });

    test('a failed delivery check also sets quote to noDeliveryLocation', () async {
      delivery.answer = const Left<Failure, DeliveryPoint>(NetworkFailure());

      await cubit.updateCart(_cart);

      expect(
        cubit.state.quote,
        const CheckoutQuoteUnavailable(CheckoutIssue.noDeliveryLocation),
      );
    });

    test('useCurrentLocation starts a fresh GPS read and check', () async {
      await ready();
      location.calls = 0;
      delivery.calls.clear();

      await cubit.useCurrentLocation();

      expect(location.calls, 1);
      expect(delivery.calls, hasLength(1));
    });
  });

  // -------------------------------------------------------------------------
  // Out-of-zone
  // -------------------------------------------------------------------------

  group('out-of-zone', () {
    test(
      'check returning ServerFailure with coordinates code sets '
      'DeliveryPointFailed.outOfZone true',
      () async {
        delivery.answer = const Left<Failure, DeliveryPoint>(
          ServerFailure(code: 'coordinates'),
        );

        await cubit.updateCart(_cart);

        final DeliveryPointStatus status = cubit.state.delivery;
        expect(status, isA<DeliveryPointFailed>());
        expect((status as DeliveryPointFailed).outOfZone, isTrue);
      },
    );

    test(
      'check returning ForbiddenFailure with coordinates code also sets outOfZone',
      () async {
        delivery.answer = const Left<Failure, DeliveryPoint>(
          ForbiddenFailure(code: 'coordinates'),
        );

        await cubit.updateCart(_cart);

        final DeliveryPointStatus status = cubit.state.delivery;
        expect((status as DeliveryPointFailed).outOfZone, isTrue);
      },
    );

    test('a failure without that code is not outOfZone', () async {
      delivery.answer = const Left<Failure, DeliveryPoint>(NetworkFailure());

      await cubit.updateCart(_cart);

      final DeliveryPointStatus status = cubit.state.delivery;
      expect((status as DeliveryPointFailed).outOfZone, isFalse);
    });
  });

  // -------------------------------------------------------------------------
  // Map pin
  // -------------------------------------------------------------------------

  group('pin', () {
    test('usePin checks the pin for the store with source mapPin', () async {
      await ready();
      delivery.calls.clear();

      await cubit.usePin(_pinPoint);

      expect(delivery.calls.single.point, _pinPoint);
      expect(delivery.calls.single.storeId, 7);
      final DeliveryPointStatus status = cubit.state.delivery;
      expect(status, isA<DeliveryPointReady>());
      expect((status as DeliveryPointReady).source, DeliveryPointSource.mapPin);
    });

    test('usePin requotes with the server distanceKm, not straight-line', () async {
      const double serverDistanceKm = 5.5;
      const DeliveryPoint pinDp = DeliveryPoint(
        storeId: 7,
        address: 'Pin Street',
        location: _pinPoint,
        distanceKm: serverDistanceKm,
        deliveryCharge: 10,
      );
      delivery.answer = const Right<Failure, DeliveryPoint>(pinDp);
      await ready(); // initial GPS path uses pinDp too — that's fine

      delivery.answer = const Right<Failure, DeliveryPoint>(pinDp);
      await cubit.usePin(_pinPoint);

      expect(checkout.quotes.last.distanceKm, serverDistanceKm);
      final CheckoutQuote q = cubit.state.quote;
      expect(q, isA<CheckoutQuoteReady>());
      expect((q as CheckoutQuoteReady).distanceKm, serverDistanceKm);
    });

    test(
      'a slow check for an older pin is dropped when a newer pin arrives',
      () async {
        await ready();
        delivery.calls.clear();

        // First pin starts a check that blocks.
        final Completer<void> firstGate = Completer<void>();
        delivery.gate = firstGate;
        final Future<void> firstPin = cubit.usePin(_gpsPoint);
        await _settle(); // let the check start (suspends on gate)

        // Second pin arrives; first gate still closed.
        delivery.gate = null;
        const GeoPoint secondPoint = GeoPoint(latitude: 25.0, longitude: 47.0);
        const DeliveryPoint secondDp = DeliveryPoint(
          storeId: 7,
          address: 'Second Pin',
          location: secondPoint,
          distanceKm: 3.0,
          deliveryCharge: 8,
        );
        delivery.answer = const Right<Failure, DeliveryPoint>(secondDp);
        await cubit.usePin(secondPoint);

        // Release the stale first check.
        firstGate.complete();
        await firstPin;

        // State reflects the second pin.
        final DeliveryPointStatus status = cubit.state.delivery;
        expect(status, isA<DeliveryPointReady>());
        expect((status as DeliveryPointReady).point.address, 'Second Pin');
      },
    );
  });

  // -------------------------------------------------------------------------
  // Quote
  // -------------------------------------------------------------------------

  group('quote', () {
    test(
      'quote request uses the storeId and distanceKm from the DeliveryPoint',
      () async {
        await ready();

        expect(checkout.quotes.single.storeId, _dp.storeId);
        expect(checkout.quotes.single.distanceKm, _dp.distanceKm);
      },
    );

    test('a failed quote is retryable', () async {
      checkout.quoteAnswer =
          const Left<Failure, OrderQuote>(NetworkFailure());
      await ready();
      expect(cubit.state.quote, const CheckoutQuoteError(NetworkFailure()));

      checkout.quoteAnswer =
          const Right<Failure, OrderQuote>(_quote);
      await cubit.retryQuote();

      expect(cubit.state.quote, isA<CheckoutQuoteReady>());
    });

    test(
      'a slow quote answer for a stale location is dropped',
      () async {
        // Block the first quote.
        final Completer<void> firstQuoteGate = Completer<void>();
        checkout.quoteGate = firstQuoteGate;

        // GPS + check will complete; quote blocks on gate.
        final Future<void> firstUpdate = cubit.updateCart(_cart);
        await _settle();

        // Change location while the first quote is still in-flight.
        checkout.quoteGate = null;
        const DeliveryPoint newDp = DeliveryPoint(
          storeId: 7,
          address: 'New Pin',
          location: _pinPoint,
          distanceKm: 9.0,
          deliveryCharge: 12,
        );
        delivery.answer = const Right<Failure, DeliveryPoint>(newDp);
        await cubit.usePin(_pinPoint); // completes with newDp + fresh quote

        // Release the now-stale first quote.
        firstQuoteGate.complete();
        await firstUpdate;

        // State reflects the pin-based quote, not the GPS one.
        expect(checkout.quotes, hasLength(2));
        final CheckoutQuote q = cubit.state.quote;
        expect(q, isA<CheckoutQuoteReady>());
        expect((q as CheckoutQuoteReady).distanceKm, 9.0);
      },
    );

    test('cart from another store re-checks the last spot', () async {
      await ready(); // GPS fix checked for store 7; _spot = (_gpsPoint, currentLocation)
      delivery.calls.clear();
      const DeliveryPoint dp8 = DeliveryPoint(
        storeId: 8,
        address: 'Store 8 Location',
        location: _gpsPoint,
        distanceKm: 3.0,
        deliveryCharge: 8,
      );
      delivery.answer = const Right<Failure, DeliveryPoint>(dp8);

      await cubit.updateCart(_cartStore8);

      expect(delivery.calls.single.storeId, 8);
      expect(delivery.calls.single.point, _gpsPoint);
    });
  });

  // -------------------------------------------------------------------------
  // Placing
  // -------------------------------------------------------------------------

  group('placing', () {
    test('placeOrder builds OrderRequest from the DeliveryPoint', () async {
      await ready();

      final Future<void> place = cubit.placeOrder(_cart);
      checkout.answerPlacement(
        const Right<Failure, PlacedOrder>(PlacedOrder(id: 9, totalAmount: 53)),
      );
      await place;

      expect(
        checkout.placed.single.$1,
        OrderRequest(
          storeId: _dp.storeId,
          orderAmount: _quote.total,
          distanceKm: _dp.distanceKm,
          deliveryAddress: _dp.address,
          location: _dp.location,
          contactPersonName: _dp.contactPersonName,
          contactPersonNumber: _dp.contactPersonNumber,
          zoneId: _dp.zoneId,
        ),
      );
    });

    test('no recipient set uses the DeliveryPoint contact', () async {
      await ready();

      final Future<void> place = cubit.placeOrder(_cart);
      checkout.answerPlacement(
        const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)),
      );
      await place;

      final OrderRequest placed = checkout.placed.single.$1;
      expect(placed.contactPersonName, _dp.contactPersonName);
      expect(placed.contactPersonNumber, _dp.contactPersonNumber);
    });

    test('a set recipient overrides the DeliveryPoint contact', () async {
      await ready();
      cubit.setRecipient(
        const DeliveryRecipient(name: 'Other Person', phone: '+966599999999'),
      );

      final Future<void> place = cubit.placeOrder(_cart);
      checkout.answerPlacement(
        const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)),
      );
      await place;

      final OrderRequest placed = checkout.placed.single.$1;
      expect(placed.contactPersonName, 'Other Person');
      expect(placed.contactPersonNumber, '+966599999999');
    });

    test(
      'belowMinimumOrder emits CheckoutIncomplete and skips the placement call',
      () async {
        checkout.quoteAnswer = const Right<Failure, OrderQuote>(
          OrderQuote(
            subtotal: 10,
            deliveryCharge: 7,
            total: 17,
            currency: 'SAR',
            belowMinimumOrder: true,
          ),
        );
        await ready();

        await cubit.placeOrder(_cart);
        await _settle();

        expect(checkout.placed, isEmpty);
        expect(notices.last, isA<CheckoutIncomplete>());
        expect(
          (notices.last as CheckoutIncomplete).issue,
          CheckoutIssue.belowMinimumOrder,
        );
      },
    );

    test(
      'unavailableCartIds emits CheckoutIncomplete and skips the placement call',
      () async {
        checkout.quoteAnswer = const Right<Failure, OrderQuote>(
          OrderQuote(
            subtotal: 40,
            deliveryCharge: 7,
            total: 47,
            currency: 'SAR',
            unavailableCartIds: <int>[1],
          ),
        );
        await ready();

        await cubit.placeOrder(_cart);
        await _settle();

        expect(checkout.placed, isEmpty);
        expect(notices.last, isA<CheckoutIncomplete>());
        expect(
          (notices.last as CheckoutIncomplete).issue,
          CheckoutIssue.unavailableItems,
        );
      },
    );

    test('sends nothing without a ready quote', () async {
      checkout.quoteAnswer =
          const Left<Failure, OrderQuote>(NetworkFailure());
      await ready();

      await cubit.placeOrder(_cart);

      expect(checkout.placed, isEmpty);
    });

    test('a second tap while placing is ignored; also ignored after placed', () async {
      await ready();

      final Future<void> first = cubit.placeOrder(_cart);
      await cubit.placeOrder(_cart); // ignored — placing == true
      checkout.answerPlacement(
        const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)),
      );
      await first;
      await cubit.placeOrder(_cart); // ignored — placedOrder != null

      expect(checkout.placed, hasLength(1));
    });

    test('a successful placement sets placedOrder', () async {
      await ready();

      final Future<void> place = cubit.placeOrder(_cart);
      checkout.answerPlacement(
        const Right<Failure, PlacedOrder>(PlacedOrder(id: 9, totalAmount: 53)),
      );
      await place;

      expect(
        cubit.state.placedOrder,
        const PlacedOrder(id: 9, totalAmount: 53),
      );
      expect(cubit.state.placing, isFalse);
    });

    test('a refusal keeps the form and reports the failure as a notice', () async {
      await ready();

      final Future<void> place = cubit.placeOrder(_cart);
      checkout.answerPlacement(
        const Left<Failure, PlacedOrder>(
          ForbiddenFailure(message: 'Out of coverage!', code: 'coordinates'),
        ),
      );
      await place;
      await _settle();

      expect(cubit.state.placing, isFalse);
      expect(cubit.state.placedOrder, isNull);
      expect(notices, <CheckoutNotice>[
        const CheckoutFailed(
          1,
          ForbiddenFailure(message: 'Out of coverage!', code: 'coordinates'),
        ),
      ]);
    });
  });

  // -------------------------------------------------------------------------
  // Idempotency key
  // -------------------------------------------------------------------------

  group('idempotency key', () {
    Future<void> attempt(Either<Failure, PlacedOrder> result) async {
      final Future<void> place = cubit.placeOrder(_cart);
      checkout.answerPlacement(result);
      await place;
    }

    test('each order attempt sends a key', () async {
      await ready();

      await attempt(const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)));

      expect(checkout.placed.single.$2, 'key-1');
    });

    test('a retry after a lost answer (NetworkFailure) reuses the key', () async {
      await ready();

      await attempt(const Left<Failure, PlacedOrder>(NetworkFailure()));
      await attempt(const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)));

      expect(
        checkout.placed.map((p) => p.$2),
        <String>['key-1', 'key-1'],
      );
    });

    test(
      'a retry while the first is still processing (inProgress) reuses the key',
      () async {
        await ready();

        await attempt(
          const Left<Failure, PlacedOrder>(
            ConflictFailure(code: IdempotencyCode.inProgress),
          ),
        );
        await attempt(const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)));

        expect(
          checkout.placed.map((p) => p.$2),
          <String>['key-1', 'key-1'],
        );
      },
    );

    test('a refused order gets a new key on the next attempt', () async {
      await ready();

      await attempt(
        const Left<Failure, PlacedOrder>(
          ForbiddenFailure(code: 'order_amount'),
        ),
      );
      await attempt(const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)));

      expect(
        checkout.placed.map((p) => p.$2),
        <String>['key-1', 'key-2'],
      );
    });

    test('a different location changes the OrderRequest and gets a new key', () async {
      await ready();

      await attempt(const Left<Failure, PlacedOrder>(NetworkFailure()));

      // Change to a pin with different address and distanceKm.
      const DeliveryPoint newDp = DeliveryPoint(
        storeId: 7,
        address: 'New Address',
        location: _pinPoint,
        distanceKm: 9.0,
        deliveryCharge: 12,
      );
      delivery.answer = const Right<Failure, DeliveryPoint>(newDp);
      await cubit.usePin(_pinPoint);

      await attempt(const Right<Failure, PlacedOrder>(PlacedOrder(id: 9)));

      expect(
        checkout.placed.map((p) => p.$2),
        <String>['key-1', 'key-2'],
      );
    });
  });

  // -------------------------------------------------------------------------
  // Notice messages (localised text)
  // -------------------------------------------------------------------------

  group('CheckoutNotice.message', () {
    setUpAll(installEnglishStrings);
    tearDownAll(removeTestStrings);

    test('explains the out-of-coverage refusal in our own words', () {
      expect(
        const CheckoutFailed(
          1,
          ForbiddenFailure(message: 'Out of coverage!', code: 'coordinates'),
        ).message,
        'This location is outside the delivery area. Pick another spot on the map.',
      );
    });

    test('an online order is not told about the cash limit', () {
      expect(
        const CheckoutFailed(
          1,
          ForbiddenFailure(
            message: 'Too much',
            code: OrderRefusalCode.orderAmount,
          ),
          online: true,
        ).message,
        'Too much',
      );
    });

    test('explains the cod-limit refusal in our own words', () {
      expect(
        const CheckoutFailed(
          1,
          ForbiddenFailure(message: 'Too much cash', code: 'order_amount'),
        ).message,
        'This order is above the cash-on-delivery limit. Remove some items and try again.',
      );
    });

    test('tells the customer an order is still being processed', () {
      expect(
        const CheckoutFailed(
          1,
          ConflictFailure(code: IdempotencyCode.inProgress),
        ).message,
        'Your order is still being processed. Check My Orders before trying again.',
      );
    });

    test('shows the server message for any other refusal', () {
      expect(
        const CheckoutFailed(
          1,
          ForbiddenFailure(message: 'Store is closed', code: 'store'),
        ).message,
        'Store is closed',
      );
    });
  });
}
