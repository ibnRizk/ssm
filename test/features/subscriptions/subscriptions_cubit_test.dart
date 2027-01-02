import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/subscriptions/domain/entities/active_subscription.dart';
import 'package:ssm/features/subscriptions/domain/entities/delivery_zone.dart';
import 'package:ssm/features/subscriptions/domain/entities/subscription_plan.dart';
import 'package:ssm/features/subscriptions/domain/repos/subscriptions_repository.dart';
import 'package:ssm/features/subscriptions/presentation/cubit/subscriptions_cubit.dart';
import 'package:ssm/features/subscriptions/presentation/cubit/subscriptions_state.dart';
import 'package:flutter_test/flutter_test.dart';

const DeliveryZone _turbah = DeliveryZone(id: 1, name: 'تربة');
const DeliveryZone _alawah = DeliveryZone(id: 2, name: 'العلاوة');

const SubscriptionPlan _monthly = SubscriptionPlan(
  id: 10,
  name: 'Monthly',
  deliveriesCount: 11,
  validityDays: 30,
  price: 100,
  currency: 'SAR',
);

const SubscriptionPlan _golden = SubscriptionPlan(
  id: 40,
  name: 'Golden',
  deliveriesCount: 44,
  validityDays: 120,
  price: 400,
  currency: 'SAR',
);

const ActiveSubscription _active = ActiveSubscription(
  id: 9,
  deliveriesTotal: 11,
  deliveriesRemaining: 7,
);

/// Every call answers through a [Completer] the test controls, so ordering
/// (and the stale-response race) is explicit rather than timing-dependent.
class _FakeRepository implements SubscriptionsRepository {
  Completer<Either<Failure, List<DeliveryZone>>> zones =
      Completer<Either<Failure, List<DeliveryZone>>>();
  Completer<Either<Failure, ActiveSubscription?>> current =
      Completer<Either<Failure, ActiveSubscription?>>();
  final Map<int, Completer<Either<Failure, List<SubscriptionPlan>>>> plans =
      <int, Completer<Either<Failure, List<SubscriptionPlan>>>>{};
  Completer<Either<Failure, int?>> purchase =
      Completer<Either<Failure, int?>>();

  int zonesCalls = 0;
  int currentCalls = 0;
  final List<int> planRequests = <int>[];
  final List<int> purchaseRequests = <int>[];

  Completer<Either<Failure, List<SubscriptionPlan>>> plansFor(int zoneId) =>
      plans.putIfAbsent(
        zoneId,
        () => Completer<Either<Failure, List<SubscriptionPlan>>>(),
      );

  @override
  Future<Either<Failure, List<DeliveryZone>>> getZones() {
    zonesCalls++;
    return zones.future;
  }

  @override
  Future<Either<Failure, ActiveSubscription?>> getCurrentSubscription() {
    currentCalls++;
    return current.future;
  }

  @override
  Future<Either<Failure, List<SubscriptionPlan>>> getPlans(int zoneId) {
    planRequests.add(zoneId);
    return plansFor(zoneId).future;
  }

  @override
  Future<Either<Failure, int?>> createPurchaseIntent(int planId) {
    purchaseRequests.add(planId);
    return purchase.future;
  }

  final Map<int, Completer<Either<Failure, List<SubscriptionPlan>>>>
  parcelPlans = <int, Completer<Either<Failure, List<SubscriptionPlan>>>>{};
  Completer<Either<Failure, List<ActiveSubscription>>> parcelSubscriptions =
      Completer<Either<Failure, List<ActiveSubscription>>>();
  final List<int> parcelPlanRequests = <int>[];
  int parcelSubscriptionsCalls = 0;

  Completer<Either<Failure, List<SubscriptionPlan>>> parcelPlansFor(
    int zoneId,
  ) => parcelPlans.putIfAbsent(
    zoneId,
    () => Completer<Either<Failure, List<SubscriptionPlan>>>(),
  );

  @override
  Future<Either<Failure, List<SubscriptionPlan>>> getParcelPlans(int zoneId) {
    parcelPlanRequests.add(zoneId);
    return parcelPlansFor(zoneId).future;
  }

  @override
  Future<Either<Failure, List<ActiveSubscription>>> getParcelSubscriptions() {
    parcelSubscriptionsCalls++;
    return parcelSubscriptions.future;
  }

  /// Answers the zones + current pair and resets them for a next load.
  void answerInit({
    Either<Failure, List<DeliveryZone>> zones = const Right(<DeliveryZone>[
      _turbah,
      _alawah,
    ]),
    Either<Failure, ActiveSubscription?> current = const Right(null),
  }) {
    this.zones.complete(zones);
    this.current.complete(current);
  }

  void resetInit() {
    zones = Completer<Either<Failure, List<DeliveryZone>>>();
    current = Completer<Either<Failure, ActiveSubscription?>>();
  }
}

void main() {
  late _FakeRepository repository;
  late SubscriptionsCubit cubit;

  setUp(() {
    repository = _FakeRepository();
    cubit = SubscriptionsCubit(repository: repository);
  });

  tearDown(() => cubit.close());

  SubscriptionsLoaded loaded() => cubit.state as SubscriptionsLoaded;

  /// Loads zones [_turbah, _alawah] and Turbah's plans.
  Future<void> loadTurbah({
    List<SubscriptionPlan> plans = const <SubscriptionPlan>[_monthly, _golden],
  }) async {
    final Future<void> load = cubit.load();
    repository.answerInit();
    await Future<void>.delayed(Duration.zero);
    repository.plansFor(1).complete(Right(plans));
    await load;
  }

  group('load', () {
    test('requests zones and current subscription concurrently', () async {
      unawaited(cubit.load());
      await Future<void>.delayed(Duration.zero);

      expect(repository.zonesCalls, 1);
      expect(repository.currentCalls, 1);
      expect(cubit.state, const SubscriptionsLoading());
    });

    test('selects the first zone and fetches its plans', () async {
      await loadTurbah();

      expect(repository.planRequests, <int>[1]);
      expect(
        loaded(),
        const SubscriptionsLoaded(
          zones: <DeliveryZone>[_turbah, _alawah],
          selectedZoneId: 1,
          plans: PlansLoaded(<SubscriptionPlan>[
            _monthly,
            _golden,
          ], bestValueId: 40),
        ),
      );
    });

    test('shows the active subscription', () async {
      final Future<void> load = cubit.load();
      repository.answerInit(current: const Right(_active));
      await Future<void>.delayed(Duration.zero);
      repository.plansFor(1).complete(const Right(<SubscriptionPlan>[]));
      await load;

      expect(loaded().current, _active);
    });

    test('a failed current-subscription call only hides the banner', () async {
      final Future<void> load = cubit.load();
      repository.answerInit(current: const Left(ServerFailure()));
      await Future<void>.delayed(Duration.zero);
      repository.plansFor(1).complete(const Right(<SubscriptionPlan>[]));
      await load;

      expect(loaded().current, isNull);
      expect(loaded().selectedZoneId, 1);
    });

    test('emits the failure when zones fail', () async {
      final Future<void> load = cubit.load();
      repository.answerInit(zones: const Left(NetworkFailure()));
      await load;

      expect(cubit.state, const SubscriptionsError(NetworkFailure()));
      expect(repository.planRequests, isEmpty);
    });

    test('no zones means no selection and no plan request', () async {
      final Future<void> load = cubit.load();
      repository.answerInit(zones: const Right(<DeliveryZone>[]));
      await load;

      expect(loaded().selectedZoneId, isNull);
      expect(loaded().plans, const PlansLoaded(<SubscriptionPlan>[]));
      expect(repository.planRequests, isEmpty);
    });

    test('a refresh keeps the selected zone', () async {
      await loadTurbah();
      final Future<void> select = cubit.selectZone(2);
      repository.plansFor(2).complete(const Right(<SubscriptionPlan>[]));
      await select;

      repository.resetInit();
      repository.plans.remove(2);
      final Future<void> refresh = cubit.load();
      repository.answerInit();
      await Future<void>.delayed(Duration.zero);
      repository.plansFor(2).complete(const Right(<SubscriptionPlan>[]));
      await refresh;

      expect(loaded().selectedZoneId, 2);
    });
  });

  group('selectZone', () {
    test('switches zone and fetches its plans', () async {
      await loadTurbah();

      final Future<void> select = cubit.selectZone(2);
      expect(loaded().selectedZoneId, 2);
      expect(loaded().plans, const PlansLoading());

      repository
          .plansFor(2)
          .complete(const Right(<SubscriptionPlan>[_monthly]));
      await select;

      expect(loaded().plans, const PlansLoaded(<SubscriptionPlan>[_monthly]));
    });

    test('drops a stale answer from the previous zone', () async {
      final Future<void> load = cubit.load();
      repository.answerInit();
      await Future<void>.delayed(Duration.zero);

      // Switch before Turbah's plans arrive; Turbah then answers late.
      final Future<void> select = cubit.selectZone(2);
      repository.plansFor(2).complete(const Right(<SubscriptionPlan>[_golden]));
      await select;
      repository
          .plansFor(1)
          .complete(const Right(<SubscriptionPlan>[_monthly]));
      await load;

      expect(loaded().selectedZoneId, 2);
      expect(loaded().plans, const PlansLoaded(<SubscriptionPlan>[_golden]));
    });

    test('selecting the current zone does nothing', () async {
      await loadTurbah();

      await cubit.selectZone(1);

      expect(repository.planRequests, <int>[1]);
    });

    test('a failed plans load can be retried', () async {
      await loadTurbah();
      final Future<void> select = cubit.selectZone(2);
      repository.plansFor(2).complete(const Left(NetworkFailure()));
      await select;
      expect(loaded().plans, const PlansError(NetworkFailure()));

      repository.plans.remove(2);
      final Future<void> retry = cubit.retryPlans();
      repository
          .plansFor(2)
          .complete(const Right(<SubscriptionPlan>[_monthly]));
      await retry;

      expect(loaded().plans, const PlansLoaded(<SubscriptionPlan>[_monthly]));
    });
  });

  group('selectProduct', () {
    const SubscriptionPlan parcel30 = SubscriptionPlan(
      id: 70,
      name: 'Parcel 30',
      deliveriesCount: 30,
      validityDays: 30,
      price: 50,
      currency: 'SAR',
      maxDistanceKm: 5,
      maxWeightKg: 5,
    );
    const ActiveSubscription parcelBalance = ActiveSubscription(
      id: 4,
      deliveriesTotal: 30,
      deliveriesRemaining: 29,
    );

    /// Opens the parcel side on Turbah and answers both parcel calls.
    Future<void> openParcels() async {
      final Future<void> open = cubit.selectProduct(
        SubscriptionProduct.parcels,
      );
      repository
          .parcelPlansFor(1)
          .complete(const Right(<SubscriptionPlan>[parcel30]));
      repository.parcelSubscriptions.complete(
        const Right(<ActiveSubscription>[parcelBalance]),
      );
      await open;
    }

    test('the delivery side loads nothing parcel-related', () async {
      await loadTurbah();

      expect(repository.parcelPlanRequests, isEmpty);
      expect(repository.parcelSubscriptionsCalls, 0);
      expect(loaded().parcelPlans, isNull);
    });

    test('first open fetches the zone parcel plans and balances', () async {
      await loadTurbah();

      final Future<void> open = cubit.selectProduct(
        SubscriptionProduct.parcels,
      );
      expect(loaded().product, SubscriptionProduct.parcels);
      expect(loaded().parcelPlans, const PlansLoading());

      repository
          .parcelPlansFor(1)
          .complete(const Right(<SubscriptionPlan>[parcel30]));
      repository.parcelSubscriptions.complete(
        const Right(<ActiveSubscription>[parcelBalance]),
      );
      await open;

      expect(repository.parcelPlanRequests, <int>[1]);
      expect(
        loaded().parcelPlans,
        const PlansLoaded(<SubscriptionPlan>[parcel30]),
      );
      expect(loaded().parcelSubscriptions, <ActiveSubscription>[parcelBalance]);
    });

    test('switching back and forth fetches only once', () async {
      await loadTurbah();
      await openParcels();

      await cubit.selectProduct(SubscriptionProduct.delivery);
      await cubit.selectProduct(SubscriptionProduct.parcels);

      expect(repository.parcelPlanRequests, <int>[1]);
      expect(repository.parcelSubscriptionsCalls, 1);
    });

    test('a zone change refetches the parcel plans once opened', () async {
      await loadTurbah();
      await openParcels();

      final Future<void> select = cubit.selectZone(2);
      expect(loaded().parcelPlans, const PlansLoading());
      repository.plansFor(2).complete(const Right(<SubscriptionPlan>[]));
      repository.parcelPlansFor(2).complete(const Right(<SubscriptionPlan>[]));
      await select;

      expect(repository.parcelPlanRequests, <int>[1, 2]);
      expect(loaded().parcelPlans, const PlansLoaded(<SubscriptionPlan>[]));
    });

    test('a failed balance fetch keeps the plans', () async {
      await loadTurbah();

      final Future<void> open = cubit.selectProduct(
        SubscriptionProduct.parcels,
      );
      repository
          .parcelPlansFor(1)
          .complete(const Right(<SubscriptionPlan>[parcel30]));
      repository.parcelSubscriptions.complete(const Left(NetworkFailure()));
      await open;

      expect(loaded().parcelSubscriptions, isEmpty);
      expect(
        loaded().parcelPlans,
        const PlansLoaded(<SubscriptionPlan>[parcel30]),
      );
    });

    test('a failed parcel plans load can be retried', () async {
      await loadTurbah();

      final Future<void> open = cubit.selectProduct(
        SubscriptionProduct.parcels,
      );
      repository.parcelPlansFor(1).complete(const Left(NetworkFailure()));
      repository.parcelSubscriptions.complete(
        const Right(<ActiveSubscription>[]),
      );
      await open;
      expect(loaded().parcelPlans, const PlansError(NetworkFailure()));

      repository.parcelPlans.remove(1);
      final Future<void> retry = cubit.retryParcelPlans();
      repository
          .parcelPlansFor(1)
          .complete(const Right(<SubscriptionPlan>[parcel30]));
      await retry;

      expect(
        loaded().parcelPlans,
        const PlansLoaded(<SubscriptionPlan>[parcel30]),
      );
    });

    test('a refresh reloads the parcel side once opened', () async {
      await loadTurbah();
      await openParcels();

      repository.resetInit();
      repository.plans.remove(1);
      repository.parcelPlans.remove(1);
      repository.parcelSubscriptions =
          Completer<Either<Failure, List<ActiveSubscription>>>();
      final Future<void> refresh = cubit.load();
      repository.answerInit();
      await Future<void>.delayed(Duration.zero);
      // Same zone: the parcel plans stay on screen while refreshing.
      expect(
        loaded().parcelPlans,
        const PlansLoaded(<SubscriptionPlan>[parcel30]),
      );
      expect(loaded().product, SubscriptionProduct.parcels);
      repository.plansFor(1).complete(const Right(<SubscriptionPlan>[]));
      repository.parcelPlansFor(1).complete(const Right(<SubscriptionPlan>[]));
      repository.parcelSubscriptions.complete(
        const Right(<ActiveSubscription>[]),
      );
      await refresh;

      expect(repository.parcelPlanRequests, <int>[1, 1]);
      expect(repository.parcelSubscriptionsCalls, 2);
      expect(loaded().parcelSubscriptions, isEmpty);
    });
  });

  group('subscribe', () {
    test('a 201 intent is reported as pending approval', () async {
      await loadTurbah();

      final Future<void> subscribe = cubit.subscribe(_golden.id);
      expect(loaded().purchase, const PurchaseInProgress(40));

      repository.purchase.complete(const Right<Failure, int?>(77));
      await subscribe;

      expect(repository.purchaseRequests, <int>[40]);
      expect(loaded().purchase, const PurchasePendingApproval(40));
    });

    test('reports a refused intent', () async {
      await loadTurbah();

      final Future<void> subscribe = cubit.subscribe(999);
      repository.purchase.complete(
        const Left<Failure, int?>(ServerFailure(message: 'Plan not found')),
      );
      await subscribe;

      expect(
        loaded().purchase,
        const PurchaseFailed(ServerFailure(message: 'Plan not found')),
      );
    });

    test('ignores a second subscribe while one is in flight', () async {
      await loadTurbah();

      final Future<void> first = cubit.subscribe(_monthly.id);
      await cubit.subscribe(_golden.id);
      repository.purchase.complete(const Right<Failure, int?>(77));
      await first;

      expect(repository.purchaseRequests, <int>[10]);
    });

    test('does nothing before the screen has loaded', () async {
      await cubit.subscribe(_monthly.id);

      expect(repository.purchaseRequests, isEmpty);
    });
  });

  group('paying online', () {
    /// Subscribes to [_golden] online; the server answers subscription 77.
    Future<void> subscribeOnline() async {
      await loadTurbah();
      repository.purchase.complete(const Right<Failure, int?>(77));
      await cubit.subscribe(_golden.id, payOnline: true);
    }

    /// Lets the reload that follows a payment finish.
    Future<void> end({required bool paid, required bool settled}) async {
      repository.resetInit();
      repository.answerInit();
      await cubit.onPaymentEnded(77, paid: paid, settled: settled);
    }

    test('a created subscription asks for its payment', () async {
      await subscribeOnline();

      expect(loaded().purchase, const PurchaseAwaitingPayment(1, 77));
    });

    test('without an id to pay for, it waits for the admin', () async {
      await loadTurbah();
      repository.purchase.complete(const Right<Failure, int?>(null));

      await cubit.subscribe(_golden.id, payOnline: true);

      expect(loaded().purchase, const PurchasePendingApproval(40));
    });

    test('trying again pays for the same subscription', () async {
      await subscribeOnline();
      await end(paid: false, settled: false);

      await cubit.subscribe(_golden.id, payOnline: true);

      expect(repository.purchaseRequests, <int>[40]);
      expect(loaded().purchase, const PurchaseAwaitingPayment(2, 77));
    });

    test('once settled, the next purchase is a new subscription', () async {
      await subscribeOnline();
      await end(paid: true, settled: true);

      await cubit.subscribe(_golden.id, payOnline: true);

      expect(repository.purchaseRequests, <int>[40, 40]);
    });

    test('a confirmed payment is reported', () async {
      await subscribeOnline();

      await end(paid: true, settled: true);

      expect(loaded().purchase, const PurchasePaid());
    });

    test('a payment that did not go through is not', () async {
      await subscribeOnline();

      await end(paid: false, settled: false);

      expect(loaded().purchase, const PurchaseIdle());
    });

    test('the current subscription is re-read afterwards', () async {
      await subscribeOnline();
      final int before = repository.currentCalls;

      await end(paid: false, settled: false);

      expect(repository.currentCalls, before + 1);
    });
  });

  test('a refresh that began during a purchase keeps its outcome', () async {
    await loadTurbah();
    final Future<void> subscribe = cubit.subscribe(_golden.id);
    repository.resetInit();
    final Future<void> refresh = cubit.load();
    repository.purchase.complete(const Right<Failure, int?>(77));
    await subscribe;

    repository.answerInit();
    await refresh;

    expect(loaded().purchase, const PurchasePendingApproval(40));
  });
}
