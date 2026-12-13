import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_repository.dart';
import 'package:ssm/core/delivery/delivery_point_status.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/location_repository.dart';
import 'package:ssm/features/catalog/domain/entities/catalog_page.dart';
import 'package:ssm/features/catalog/domain/entities/store.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request.dart';
import 'package:ssm/features/pharmacy/domain/entities/prescription_image.dart';
import 'package:ssm/features/pharmacy/domain/repos/pharmacy_repository.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_order_cubit.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_order_state.dart';

import '../../helpers/fake_catalog_repository.dart';

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

const GeoPoint _gpsPoint = GeoPoint(latitude: 24.71, longitude: 46.68);
const GeoPoint _pinPoint = GeoPoint(latitude: 24.72, longitude: 46.69);

const PrescriptionImage _photo = PrescriptionImage(
  path: '/tmp/rx.jpg',
  fileName: 'rx.jpg',
  sizeBytes: 1024,
);

// ---------------------------------------------------------------------------
// Hand-written fakes
// ---------------------------------------------------------------------------

class _FakeLocationRepository implements LocationRepository {
  Either<Failure, GeoPoint> answer = const Right<Failure, GeoPoint>(_gpsPoint);

  /// Set before a call to hold the GPS until released.
  Completer<void>? gate;

  @override
  Future<Either<Failure, GeoPoint>> getCurrentLocation() async {
    await gate?.future;
    return answer;
  }
}

class _FakeDeliveryPointRepository implements DeliveryPointRepository {
  /// A non-null [failure] is returned instead of a successful point.
  Failure? failure;

  /// Set to hold the check until released.
  Completer<void>? gate;

  int checkCalls = 0;
  int? lastStoreId;

  @override
  Future<Either<Failure, DeliveryPoint>> check({
    required int storeId,
    required GeoPoint point,
  }) async {
    checkCalls++;
    lastStoreId = storeId;
    await gate?.future;
    if (failure != null) return Left<Failure, DeliveryPoint>(failure!);
    return Right<Failure, DeliveryPoint>(
      DeliveryPoint(
        storeId: storeId,
        address: 'Al Olaya, Riyadh',
        location: point,
        distanceKm: 2.0,
        deliveryCharge: 15.0,
        contactPersonName: 'Sara Customer',
        contactPersonNumber: '+966512345678',
      ),
    );
  }
}

class _FakePharmacyRepository implements PharmacyRepository {
  PharmacyRequestDraft? submitted;
  Either<Failure, PharmacyRequestReceipt> submitAnswer =
      const Right<Failure, PharmacyRequestReceipt>(
        PharmacyRequestReceipt(id: 12, warning: 'Prices may change.'),
      );
  Either<Failure, PrescriptionImage?> pickAnswer =
      const Right<Failure, PrescriptionImage?>(null);

  @override
  Future<Either<Failure, PharmacyRequestReceipt>> submit(
    PharmacyRequestDraft draft,
  ) async {
    submitted = draft;
    return submitAnswer;
  }

  @override
  Future<Either<Failure, PrescriptionImage?>> pickPrescription(
    PrescriptionSource source,
  ) async => pickAnswer;
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Bloc delivers stream events asynchronously — let them arrive.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeCatalogRepository catalog;
  late _FakeLocationRepository location;
  late _FakeDeliveryPointRepository deliveryPoint;
  late _FakePharmacyRepository pharmacy;
  late PharmacyOrderCubit cubit;
  late List<PharmacyNotice> notices;
  late StreamSubscription<PharmacyOrderState> subscription;

  setUp(() {
    catalog = FakeCatalogRepository();
    location = _FakeLocationRepository();
    deliveryPoint = _FakeDeliveryPointRepository();
    pharmacy = _FakePharmacyRepository();
    cubit = PharmacyOrderCubit(
      pharmacyRepository: pharmacy,
      catalogRepository: catalog,
      deliveryPointRepository: deliveryPoint,
      locationRepository: location,
    );
    notices = <PharmacyNotice>[];
    subscription = cubit.stream.listen((PharmacyOrderState state) {
      if (state.notice case final PharmacyNotice notice) notices.add(notice);
    });
  });

  tearDown(() async {
    await subscription.cancel();
    await cubit.close();
  });

  /// Loads pharmacies [4, 5]; GPS runs alongside and completes (no gate set).
  Future<void> loadOptions() async {
    final Future<void> load = cubit.loadOptions();
    catalog.storeCalls.last.succeed(storesPage(<int>[4, 5], total: 2));
    await load;
  }

  /// Loads pharmacies then selects [pharmacyId]; delivery becomes
  /// [DeliveryPointReady] once the server check completes.
  Future<void> loadAndSelect(int pharmacyId) async {
    await loadOptions();
    await cubit.selectPharmacy(pharmacyId);
  }

  // -------------------------------------------------------------------------
  // loadOptions
  // -------------------------------------------------------------------------

  test('offers only the pharmacy category stores', () async {
    await loadOptions();

    final PendingCall<CatalogPage<Store>> call = catalog.storeCalls.single;
    expect(call.method, 'getCategoryStores', reason: 'not every zone store');
    expect(call.categoryId, PharmacyOrderCubit.pharmacyCategoryId);
    expect(PharmacyOrderCubit.pharmacyCategoryId, 3);
  });

  test(
    'loadOptions reads GPS alongside pharmacies; delivery is None before pharmacy picked',
    () async {
      await loadOptions();

      expect(cubit.state.options, isA<PharmacyOptionsLoaded>());
      // GPS fix arrived but no pharmacy → spot held, delivery still None.
      expect(cubit.state.delivery, isA<DeliveryPointNone>());
    },
  );

  test('a failed options load is an error the screen can retry', () async {
    final Future<void> load = cubit.loadOptions();
    catalog.storeCalls.single.fail(const NetworkFailure());
    await load;

    expect(cubit.state.options, const PharmacyOptionsError(NetworkFailure()));
  });

  // -------------------------------------------------------------------------
  // GPS / location
  // -------------------------------------------------------------------------

  test(
    'GPS fix before pharmacy chosen leaves delivery DeliveryPointNone (spot held)',
    () async {
      await loadOptions();

      // GPS fix is complete but pharmacyId is null → _check emits None.
      expect(cubit.state.delivery, isA<DeliveryPointNone>());
      expect(deliveryPoint.checkCalls, 0, reason: 'no pharmacy to check against');
    },
  );

  test(
    'selectPharmacy checks the held GPS spot → DeliveryPointReady(currentLocation)',
    () async {
      await loadOptions();

      await cubit.selectPharmacy(4);

      expect(cubit.state.delivery, isA<DeliveryPointReady>());
      expect(
        (cubit.state.delivery as DeliveryPointReady).source,
        DeliveryPointSource.currentLocation,
      );
      expect(deliveryPoint.lastStoreId, 4);
    },
  );

  test('GPS LocationFailure leaves delivery DeliveryPointFailed', () async {
    location.answer = const Left<Failure, GeoPoint>(
      LocationFailure(reason: LocationFailureReason.serviceDisabled),
    );

    await loadOptions();

    expect(cubit.state.delivery, isA<DeliveryPointFailed>());
  });

  test(
    'a pin outside the store zone produces DeliveryPointFailed.outOfZone',
    () async {
      deliveryPoint.failure = const ServerFailure(code: deliveryOutOfZoneCode);

      await loadOptions();
      await cubit.selectPharmacy(4);

      final DeliveryPointFailed failed =
          cubit.state.delivery as DeliveryPointFailed;
      expect(failed.outOfZone, isTrue);
    },
  );

  test('usePin delivers to a map pin with mapPin source', () async {
    await loadAndSelect(4);

    await cubit.usePin(_pinPoint);

    expect(cubit.state.delivery, isA<DeliveryPointReady>());
    expect(
      (cubit.state.delivery as DeliveryPointReady).source,
      DeliveryPointSource.mapPin,
    );
  });

  test(
    'a stale GPS answer is dropped when a newer useCurrentLocation starts',
    () async {
      // Full setup: options loaded, GPS fix received, pharmacy checked.
      await loadAndSelect(4);

      // Gate the GPS for the next call.
      final Completer<void> gpsGate = Completer<void>();
      location.gate = gpsGate;
      final Future<void> loc1 =
          cubit.useCurrentLocation(); // seq bumped to N, gated

      // Start a second location call while the first is pending.
      location.gate = null; // let this one complete immediately
      await cubit.useCurrentLocation(); // seq bumped to N+1, completes now

      final DeliveryPointStatus afterLoc2 = cubit.state.delivery;
      expect(afterLoc2, isA<DeliveryPointReady>());

      // Complete the gated GPS — seq N < _locationSeq N+1 → result dropped.
      gpsGate.complete();
      await loc1;

      expect(
        cubit.state.delivery,
        afterLoc2,
        reason: 'stale check must not overwrite the newer result',
      );
    },
  );

  // -------------------------------------------------------------------------
  // selectPharmacy
  // -------------------------------------------------------------------------

  test('switching pharmacy re-checks the held spot for the new store', () async {
    await loadOptions();
    await cubit.selectPharmacy(4);
    final int checksBefore = deliveryPoint.checkCalls;

    await cubit.selectPharmacy(5);

    expect(deliveryPoint.checkCalls, checksBefore + 1);
    expect(deliveryPoint.lastStoreId, 5);
    expect(cubit.state.pharmacyId, 5);
    expect(cubit.state.delivery, isA<DeliveryPointReady>());
  });

  test('a reload keeps pharmacy that still exists', () async {
    await loadOptions();
    await cubit.selectPharmacy(5);

    await loadOptions(); // second load; GPS not re-read (_located = true)

    expect(cubit.state.pharmacyId, 5);
    expect(cubit.state.selectedPharmacy?.id, 5);
    expect(
      cubit.state.delivery,
      isA<DeliveryPointReady>(),
      reason: 'checked delivery survives reload when pharmacy stays in list',
    );
  });

  // -------------------------------------------------------------------------
  // submit — validation
  // -------------------------------------------------------------------------

  test('submit without a pharmacy reports noPharmacy', () async {
    await loadOptions();

    await cubit.submit('Vitamin D');
    await _settle();

    expect(
      notices.single,
      const PharmacyIncomplete(1, PharmacyRequestIssue.noPharmacy),
    );
    expect(pharmacy.submitted, isNull);
  });

  test('submit without a checked location reports noDeliveryLocation', () async {
    // GPS fails → _spot never set → selectPharmacy won't trigger a check.
    location.answer = const Left<Failure, GeoPoint>(
      LocationFailure(reason: LocationFailureReason.serviceDisabled),
    );

    await loadOptions();
    await cubit.selectPharmacy(4); // _spot is null, delivery is DeliveryPointFailed

    await cubit.submit('Vitamin D');
    await _settle();

    expect(
      notices.single,
      const PharmacyIncomplete(1, PharmacyRequestIssue.noDeliveryLocation),
    );
    expect(pharmacy.submitted, isNull);
  });

  test('needs a text or a photo to submit', () async {
    await loadAndSelect(4);

    await cubit.submit('   ');
    await _settle();

    expect(
      notices.single,
      const PharmacyIncomplete(1, PharmacyRequestIssue.noContent),
    );
  });

  // -------------------------------------------------------------------------
  // submit — happy path and draft construction
  // -------------------------------------------------------------------------

  test(
    'submit builds draft from checked point; point contact used when no recipient set',
    () async {
      await loadAndSelect(4);

      await cubit.submit('  Vitamin D  ');

      expect(
        pharmacy.submitted,
        const PharmacyRequestDraft(
          pharmacyStoreId: 4,
          requestText: 'Vitamin D',
          deliveryAddress: 'Al Olaya, Riyadh',
          location: _gpsPoint,
          recipientName: 'Sara Customer',
          recipientPhone: '+966512345678',
        ),
      );
      expect(
        cubit.state.receipt,
        const PharmacyRequestReceipt(id: 12, warning: 'Prices may change.'),
      );
      expect(cubit.state.submitting, isFalse);
    },
  );

  test('submit uses explicit recipient override when set', () async {
    await loadAndSelect(4);
    cubit.setRecipient(
      const DeliveryRecipient(name: 'Ali Hassan', phone: '+966500000001'),
    );

    await cubit.submit('Vitamin D');

    expect(pharmacy.submitted?.recipientName, 'Ali Hassan');
    expect(pharmacy.submitted?.recipientPhone, '+966500000001');
  });

  test('a photo alone is enough to submit', () async {
    await loadAndSelect(4);
    pharmacy.pickAnswer = const Right<Failure, PrescriptionImage?>(_photo);
    await cubit.pickPrescription(PrescriptionSource.gallery);

    await cubit.submit('');

    expect(pharmacy.submitted?.prescription, _photo);
    expect(pharmacy.submitted?.requestText, isNull);
  });

  test('a refused request keeps the form and reports why', () async {
    await loadAndSelect(5);
    pharmacy.submitAnswer = const Left<Failure, PharmacyRequestReceipt>(
      ServerFailure(message: 'Not an active pharmacy'),
    );

    await cubit.submit('Vitamin D');

    expect(cubit.state.receipt, isNull);
    expect(cubit.state.pharmacyId, 5);
    await _settle();
    expect(
      notices.single,
      const PharmacyActionFailed(
        1,
        ServerFailure(message: 'Not an active pharmacy'),
      ),
    );
  });

  // -------------------------------------------------------------------------
  // Prescription picking
  // -------------------------------------------------------------------------

  test('a photo the backend would refuse is not attached', () async {
    pharmacy.pickAnswer = const Right<Failure, PrescriptionImage?>(
      PrescriptionImage(
        path: '/tmp/rx.heic',
        fileName: 'rx.heic',
        sizeBytes: 1,
      ),
    );

    await cubit.pickPrescription(PrescriptionSource.camera);

    expect(cubit.state.prescription, isNull);
    await _settle();
    expect(
      notices.single,
      const PrescriptionRejected(1, PrescriptionImageIssue.unsupportedType),
    );
  });

  test('a cancelled pick changes nothing', () async {
    await cubit.pickPrescription(PrescriptionSource.gallery);

    expect(cubit.state.prescription, isNull);
    expect(cubit.state.picking, isFalse);
    await _settle();
    expect(notices, isEmpty);
  });

  test('a camera that will not open is reported', () async {
    pharmacy.pickAnswer =
        const Left<Failure, PrescriptionImage?>(MediaPickerFailure());

    await cubit.pickPrescription(PrescriptionSource.camera);
    await _settle();

    expect(notices.single, const PharmacyActionFailed(1, MediaPickerFailure()));
  });

  test('removing the photo detaches it', () async {
    pharmacy.pickAnswer = const Right<Failure, PrescriptionImage?>(_photo);
    await cubit.pickPrescription(PrescriptionSource.gallery);

    cubit.removePrescription();

    expect(cubit.state.prescription, isNull);
  });
}
