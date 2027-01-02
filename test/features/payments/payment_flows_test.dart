import 'package:dartz/dartz.dart' show Either, Right;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_repository.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/location_repository.dart';
import 'package:ssm/core/maps/route_cubit.dart';
import 'package:ssm/core/session/session_cubit.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/account/domain/entities/customer_profile.dart';
import 'package:ssm/features/account/domain/repos/account_repository.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_draft.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_quote.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_status.dart';
import 'package:ssm/features/c2c_parcels/presentation/cubit/c2c_parcel_tracking_cubit.dart';
import 'package:ssm/features/c2c_parcels/presentation/cubit/create_parcel_cubit.dart';
import 'package:ssm/features/c2c_parcels/presentation/screens/c2c_parcel_tracking_screen.dart';
import 'package:ssm/features/c2c_parcels/presentation/screens/create_parcel_screen.dart';
import 'package:ssm/features/cart/domain/entities/cart.dart';
import 'package:ssm/features/cart/domain/repos/cart_repository.dart';
import 'package:ssm/features/cart/presentation/cubit/cart_cubit.dart';
import 'package:ssm/features/checkout/domain/entities/order_quote.dart';
import 'package:ssm/features/checkout/domain/entities/order_request.dart';
import 'package:ssm/features/checkout/domain/repos/checkout_repository.dart';
import 'package:ssm/features/checkout/presentation/cubit/checkout_cubit.dart';
import 'package:ssm/features/checkout/presentation/screens/order_confirmation_screen.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_tracking.dart';
import 'package:ssm/features/order_tracking/domain/repos/order_tracking_repository.dart';
import 'package:ssm/features/order_tracking/presentation/cubit/order_tracking_cubit.dart';
import 'package:ssm/features/order_tracking/presentation/screens/order_tracking_screen.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/store_requests/domain/repos/store_requests_repository.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_request_cubit.dart';
import 'package:ssm/features/store_requests/presentation/screens/store_request_screen.dart';
import 'package:ssm/features/subscriptions/domain/entities/active_subscription.dart';
import 'package:ssm/features/subscriptions/domain/entities/delivery_zone.dart';
import 'package:ssm/features/subscriptions/domain/entities/subscription_plan.dart';
import 'package:ssm/features/subscriptions/domain/repos/subscriptions_repository.dart';
import 'package:ssm/features/subscriptions/presentation/cubit/subscriptions_cubit.dart';
import 'package:ssm/features/subscriptions/presentation/screens/subscriptions_screen.dart';

import '../../helpers/fake_maps_repository.dart';
import '../../helpers/fake_realtime_repository.dart';
import '../../helpers/fake_session_repository.dart';
import '../../helpers/payment_app.dart';
import '../c2c_parcels/fake_c2c_parcels_repository.dart';

/// Each screen that can be paid from, as the customer uses it: what it
/// asks the payment screen for, and where it goes once that answers.

const PaymentResult _paid = PaymentResult(PaymentOutcome.paid, orderId: 200);
const PaymentResult _notPaid = PaymentResult(PaymentOutcome.notPaid);
const PaymentResult _unconfirmed = PaymentResult(PaymentOutcome.unconfirmed);

const GeoPoint _point = GeoPoint(latitude: 24.71, longitude: 46.68);

// --- Checkout ---

class _Cart extends Fake implements CartRepository {
  @override
  Future<Either<Failure, Cart>> getCart() async => Right<Failure, Cart>(
    Cart(const <CartLine>[
      CartLine(
        id: 1,
        itemId: 10,
        name: 'Burger',
        unitPrice: 20,
        quantity: 2,
        storeId: 7,
      ),
    ]),
  );
}

class _Location extends Fake implements LocationRepository {
  @override
  Future<Either<Failure, GeoPoint>> getCurrentLocation() async =>
      const Right<Failure, GeoPoint>(_point);
}

class _DeliveryPoints extends Fake implements DeliveryPointRepository {
  @override
  Future<Either<Failure, DeliveryPoint>> check({
    required int storeId,
    required GeoPoint point,
  }) async => const Right<Failure, DeliveryPoint>(
    DeliveryPoint(
      storeId: 7,
      zoneId: 1,
      address: 'Olaya St 12, Riyadh',
      location: _point,
      distanceKm: 2.5,
      deliveryCharge: 7,
      contactPersonName: 'Sara',
      contactPersonNumber: '+966500000000',
    ),
  );
}

class _Checkout extends Fake implements CheckoutRepository {
  final List<OrderRequest> placed = <OrderRequest>[];

  @override
  Future<Either<Failure, OrderQuote>> getQuote(QuoteRequest request) async =>
      const Right<Failure, OrderQuote>(
        OrderQuote(
          subtotal: 40,
          deliveryCharge: 7,
          tax: 6,
          total: 53,
          currency: 'SAR',
        ),
      );

  @override
  Future<Either<Failure, PlacedOrder>> placeOrder(
    OrderRequest request, {
    required String idempotencyKey,
  }) async {
    placed.add(request);
    return const Right<Failure, PlacedOrder>(
      PlacedOrder(id: 100, totalAmount: 53),
    );
  }
}

// --- Store request ---

class _StoreRequests extends Fake implements StoreRequestsRepository {
  int accepts = 0;

  @override
  Future<Either<Failure, StoreRequestDetails>> getRequest(int id) async =>
      const Right<Failure, StoreRequestDetails>(
        StoreRequestDetails(
          id: 51,
          status: StoreRequestStatus.quoted,
          itemsAmount: 18.5,
          deliveryFee: 11.5,
          totalAmount: 30,
        ),
      );

  @override
  Future<Either<Failure, StoreQuoteAcceptance>> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) async {
    accepts++;
    return const Right<Failure, StoreQuoteAcceptance>(
      StoreQuoteAcceptance(orderId: 300, total: 30),
    );
  }
}

// --- Order tracking ---

class _Orders extends Fake implements OrderTrackingRepository {
  OrderSummary summary;

  _Orders(this.summary);

  @override
  Future<Either<Failure, OrderSummary>> getSummary(int orderId) async =>
      Right<Failure, OrderSummary>(summary);

  @override
  Future<Either<Failure, List<OrderLine>>> getLines(int orderId) async =>
      const Right<Failure, List<OrderLine>>(<OrderLine>[
        OrderLine(name: 'Burger', quantity: 2, unitPrice: 20),
      ]);

  @override
  Future<Either<Failure, OrderTracking>> getTracking(int orderId) async =>
      Right<Failure, OrderTracking>(
        OrderTracking(orderId: orderId),
      );
}

OrderSummary _order({
  String status = 'pending',
  String payment = 'unpaid',
  String method = 'digital_payment',
}) => OrderSummary(
  id: 9,
  legacyStatus: status,
  paymentMethod: method,
  paymentStatus: payment,
);

// --- Parcels ---

class _Accounts extends Fake implements AccountRepository {
  @override
  Future<Either<Failure, CustomerProfile>> getProfile() async =>
      const Right<Failure, CustomerProfile>(
        CustomerProfile(name: 'Sara', phone: '+966500000001'),
      );
}

C2cParcelDetails _parcel(C2cParcelStatus status) => C2cParcelDetails(
  id: 12,
  reference: 'C2C-1',
  viewerRole: C2cViewerRole.sender,
  status: status,
  statusVersion: 1,
  item: const C2cParcelItem(),
  sender: const C2cParty(),
  recipient: const C2cParty(),
  paymentMethod: C2cPaymentMethod.online,
);

// --- Subscriptions ---

class _Subscriptions extends Fake implements SubscriptionsRepository {
  int intents = 0;

  @override
  Future<Either<Failure, List<DeliveryZone>>> getZones() async =>
      const Right<Failure, List<DeliveryZone>>(<DeliveryZone>[
        DeliveryZone(id: 1, name: 'Turbah'),
      ]);

  @override
  Future<Either<Failure, ActiveSubscription?>> getCurrentSubscription() async =>
      const Right<Failure, ActiveSubscription?>(null);

  @override
  Future<Either<Failure, List<SubscriptionPlan>>> getPlans(int zoneId) async =>
      const Right<Failure, List<SubscriptionPlan>>(<SubscriptionPlan>[
        SubscriptionPlan(
          id: 10,
          name: 'Monthly',
          deliveriesCount: 11,
          validityDays: 30,
          price: 100,
          currency: 'SAR',
        ),
      ]);

  @override
  Future<Either<Failure, int?>> createPurchaseIntent(int planId) async {
    intents++;
    return const Right<Failure, int?>(77);
  }
}

void main() {
  installScreenDependencies();
  setUpAll(() => initializeDateFormatting('en'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await PaymentApp.settle(tester);
  }

  /// Snack bars and polls keep timers; closing the screen ends them.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  }

  group('checkout', () {
    late _Checkout checkout;

    Future<PaymentApp> open(
      WidgetTester tester,
      PaymentResult result, {
      bool online = true,
    }) async {
      checkout = _Checkout();
      final CartCubit cart = CartCubit(repository: _Cart());
      await cart.load();
      addTearDown(cart.close);
      final PaymentApp app = PaymentApp(
        result: result,
        online: online,
        screen: MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<CartCubit>.value(value: cart),
            BlocProvider<CheckoutCubit>(
              create: (_) => CheckoutCubit(
                checkoutRepository: checkout,
                deliveryPointRepository: _DeliveryPoints(),
                locationRepository: _Location(),
              ),
            ),
          ],
          child: const OrderConfirmationScreen(),
        ),
      );
      await app.pump(tester);
      return app;
    }

    testWidgets('online: places, pays for that order, then tracks it', (
      WidgetTester tester,
    ) async {
      final PaymentApp app = await open(tester, _paid);
      await tap(tester, find.text(Strings.paymentMethodOnline));

      await tap(
        tester,
        find.text(Strings.orderConfirmationConfirmOnlineButton),
      );

      expect(checkout.placed.single.paymentMethod, OrderPaymentMethod.online);
      expect(app.requested, const <PaymentRequest>[
        PaymentRequest(subject: PaymentSubject.order, id: 100),
      ]);
      expect(find.text('at /order-tracking/100'), findsOneWidget);
      await close(tester);
    });

    testWidgets('not paid: still its tracking, and no "order placed"', (
      WidgetTester tester,
    ) async {
      await open(tester, _notPaid);
      await tap(tester, find.text(Strings.paymentMethodOnline));

      await tap(
        tester,
        find.text(Strings.orderConfirmationConfirmOnlineButton),
      );

      expect(find.text('at /order-tracking/100'), findsOneWidget);
      expect(find.textContaining(Strings.checkoutOrderPlaced), findsNothing);
      await close(tester);
    });

    testWidgets('cash never opens the payment', (WidgetTester tester) async {
      final PaymentApp app = await open(tester, _paid);

      await tap(tester, find.text(Strings.orderConfirmationConfirmButton));

      expect(app.requested, isEmpty);
      expect(
        checkout.placed.single.paymentMethod,
        OrderPaymentMethod.cashOnDelivery,
      );
      await close(tester);
    });

    testWidgets('switched off: online is not offered', (
      WidgetTester tester,
    ) async {
      await open(tester, _paid, online: false);

      expect(find.text(Strings.paymentMethodOnline), findsNothing);
      await close(tester);
    });
  });

  group('store request', () {
    late _StoreRequests requests;

    Future<PaymentApp> open(
      WidgetTester tester,
      PaymentResult result, {
      bool online = true,
    }) async {
      requests = _StoreRequests();
      final PaymentApp app = PaymentApp(
        result: result,
        online: online,
        screen: BlocProvider<StoreRequestCubit>(
          create: (_) => StoreRequestCubit(
            requestId: 51,
            repository: requests,
            realtime: FakeRealtimeRepository(),
          )..load(),
          child: const StoreRequestScreen(),
        ),
      );
      await app.pump(tester);
      return app;
    }

    testWidgets('paid: tracks the order it became, never accepting', (
      WidgetTester tester,
    ) async {
      final PaymentApp app = await open(tester, _paid);

      await tap(tester, find.text(Strings.paymentMethodOnline));

      expect(app.requested, const <PaymentRequest>[
        PaymentRequest(subject: PaymentSubject.storeRequest, id: 51),
      ]);
      expect(requests.accepts, 0);
      expect(find.text('at /order-tracking/200'), findsOneWidget);
      await close(tester);
    });

    testWidgets('unconfirmed: cash is locked, so it is not paid twice', (
      WidgetTester tester,
    ) async {
      await open(tester, _unconfirmed);
      await tap(tester, find.text(Strings.paymentMethodOnline));
      expect(
        find.text(Strings.storeRequestPaymentUnconfirmed),
        findsOneWidget,
      );

      await tap(tester, find.text(Strings.storeRequestAcceptCash));

      expect(requests.accepts, 0);
      await close(tester);
    });

    testWidgets('not paid: cash is still possible', (
      WidgetTester tester,
    ) async {
      await open(tester, _notPaid);
      await tap(tester, find.text(Strings.paymentMethodOnline));

      await tap(tester, find.text(Strings.storeRequestAcceptCash));

      expect(requests.accepts, 1);
      await close(tester);
    });
  });

  group('order tracking', () {
    Future<PaymentApp> open(WidgetTester tester, _Orders orders) async {
      final PaymentApp app = PaymentApp(
        result: _paid,
        screen: MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<OrderTrackingCubit>(
              create: (_) =>
                  OrderTrackingCubit(orderId: 9, repository: orders)..load(),
            ),
            BlocProvider<RouteCubit>(
              create: (_) => RouteCubit(repository: FakeMapsRepository()),
            ),
            BlocProvider<SessionCubit>(
              create: (_) =>
                  SessionCubit(repository: FakeSessionRepository()),
            ),
          ],
          child: const OrderTrackingScreen(),
        ),
      );
      await app.pump(tester);
      return app;
    }

    testWidgets('an unpaid order offers "Pay now", and shows it was paid', (
      WidgetTester tester,
    ) async {
      final _Orders orders = _Orders(_order());
      final PaymentApp app = await open(tester, orders);
      expect(find.text(Strings.paymentAwaitingTitle), findsWidgets);
      orders.summary = _order(payment: 'paid');

      await tap(tester, find.text(Strings.paymentPayNow));

      expect(app.requested, const <PaymentRequest>[
        PaymentRequest(subject: PaymentSubject.order, id: 9),
      ]);
      expect(find.text(Strings.paymentPayNow), findsNothing);
      expect(find.text(Strings.orderTrackingPaidOnline), findsOneWidget);
      await close(tester);
    });

    testWidgets('a cash order never asks for a payment', (
      WidgetTester tester,
    ) async {
      await open(tester, _Orders(_order(method: 'cash_on_delivery')));

      expect(find.text(Strings.paymentPayNow), findsNothing);
      await close(tester);
    });

    testWidgets('a failed order that was paid does not say "not charged"', (
      WidgetTester tester,
    ) async {
      await open(tester, _Orders(_order(status: 'failed', payment: 'paid')));

      expect(find.text(Strings.orderTrackingFailedPaidOnline), findsOneWidget);
      expect(
        find.text(Strings.orderTrackingFailedDescription),
        findsNothing,
      );
      await close(tester);
    });
  });

  group('parcel', () {
    late FakeC2cParcelsRepository parcels;

    setUp(() => parcels = FakeC2cParcelsRepository());

    testWidgets('sent online: pays for it, then tracks it', (
      WidgetTester tester,
    ) async {
      parcels
        ..onPick = ((_, _) async =>
            const Right<Failure, List<C2cParcelPhoto>>(<C2cParcelPhoto>[
              C2cParcelPhoto(
                path: '/tmp/a.jpg',
                fileName: 'a.jpg',
                sizeBytes: 10,
              ),
            ]))
        ..onCreate = ((_, _) async => Right<Failure, C2cParcelDetails>(
          _parcel(C2cParcelStatus.quoted),
        ));
      final CreateParcelCubit cubit = CreateParcelCubit(
        repository: parcels,
        accountRepository: _Accounts(),
        request: const C2cQuoteRequest(
          sender: _point,
          recipient: _point,
          category: ParcelCategory.small,
          weightKg: 1,
          isFragile: false,
        ),
        quote: C2cParcelQuote(
          quoteToken: 'tok',
          baseTotalFee: 15,
          subscriptionDiscount: 0,
          totalFee: 15,
          currency: 'SAR',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );
      addTearDown(cubit.close);
      final PaymentApp app = PaymentApp(
        result: _notPaid,
        screen: BlocProvider<CreateParcelCubit>.value(
          value: cubit,
          child: const CreateParcelScreen(),
        ),
      );
      await app.pump(tester);
      await tap(tester, find.text(Strings.createParcelPaymentOnline));

      // The form has its own tests; this is what its button sends.
      await cubit.pickPhotos(C2cPhotoSource.gallery);
      await cubit.submit(
        const CreateParcelForm(
          senderAddress: '',
          recipientName: 'Rami',
          recipientPhone: '0500000002',
          recipientAddress: '',
          prohibitedItemsAcknowledged: true,
        ),
      );
      await PaymentApp.settle(tester);

      expect(
        parcels.creates.single.$1.paymentMethod,
        C2cPaymentMethod.online,
      );
      expect(app.requested, const <PaymentRequest>[
        PaymentRequest(subject: PaymentSubject.parcel, id: 12),
      ]);
      expect(find.text('at /c2c-parcel/12'), findsOneWidget);
      expect(find.text(Strings.createParcelCreated), findsNothing);
      await close(tester);
    });

    testWidgets('left unpaid, its tracking offers "Pay now"', (
      WidgetTester tester,
    ) async {
      C2cParcelStatus status = C2cParcelStatus.quoted;
      parcels
        ..onDetails = (() async =>
            Right<Failure, C2cParcelDetails>(_parcel(status)))
        ..onTracking = (() async => Right<Failure, C2cParcelTracking>(
          C2cParcelTracking(status: status, statusVersion: 1, isTerminal: false),
        ));
      final PaymentApp app = PaymentApp(
        result: _paid,
        screen: MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<C2cParcelTrackingCubit>(
              create: (_) => C2cParcelTrackingCubit(
                parcelId: 12,
                repository: parcels,
                realtime: FakeRealtimeRepository(),
              )..load(),
            ),
            BlocProvider<RouteCubit>(
              create: (_) => RouteCubit(repository: FakeMapsRepository()),
            ),
          ],
          child: const C2cParcelTrackingScreen(),
        ),
      );
      await app.pump(tester);
      status = C2cParcelStatus.dispatching;

      await tap(tester, find.text(Strings.paymentPayNow));

      expect(app.requested, const <PaymentRequest>[
        PaymentRequest(subject: PaymentSubject.parcel, id: 12),
      ]);
      expect(find.text(Strings.paymentPayNow), findsNothing);
      await close(tester);
    });
  });

  group('subscription', () {
    late _Subscriptions subscriptions;

    Future<PaymentApp> open(
      WidgetTester tester,
      PaymentResult result, {
      bool online = true,
    }) async {
      subscriptions = _Subscriptions();
      final PaymentApp app = PaymentApp(
        result: result,
        online: online,
        screen: Scaffold(
          body: BlocProvider<SubscriptionsCubit>(
            create: (_) =>
                SubscriptionsCubit(repository: subscriptions)..load(),
            child: const SubscriptionsScreen(),
          ),
        ),
      );
      await app.pump(tester);
      return app;
    }

    Future<void> subscribe(WidgetTester tester, String confirm) async {
      await tap(tester, find.text('Monthly'));
      await tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(confirm),
        ),
      );
    }

    testWidgets('pays for the subscription it created', (
      WidgetTester tester,
    ) async {
      final PaymentApp app = await open(tester, _paid);

      await subscribe(tester, Strings.paymentMethodOnline);

      expect(app.requested, const <PaymentRequest>[
        PaymentRequest(subject: PaymentSubject.subscription, id: 77),
      ]);
      expect(find.text(Strings.subscriptionsActivated), findsOneWidget);
      await close(tester);
    });

    testWidgets('not paid, a second try pays for the same one', (
      WidgetTester tester,
    ) async {
      final PaymentApp app = await open(tester, _notPaid);

      await subscribe(tester, Strings.paymentMethodOnline);
      expect(find.text(Strings.subscriptionsActivated), findsNothing);
      await subscribe(tester, Strings.paymentMethodOnline);

      expect(subscriptions.intents, 1);
      expect(app.requested, hasLength(2));
      await close(tester);
    });

    testWidgets('switched off: waits for the admin, as before', (
      WidgetTester tester,
    ) async {
      final PaymentApp app = await open(tester, _paid, online: false);

      await subscribe(tester, Strings.subscriptionsSubscribeButton);

      expect(app.requested, isEmpty);
      expect(subscriptions.intents, 1);
      await close(tester);
    });
  });
}
