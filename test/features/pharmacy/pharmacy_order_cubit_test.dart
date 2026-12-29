import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_status.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/location_repository.dart';
import 'package:ssm/core/maps/map_place.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/catalog/domain/entities/catalog_page.dart';
import 'package:ssm/features/catalog/domain/entities/store.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request.dart';
import 'package:ssm/features/pharmacy/domain/entities/prescription_image.dart';
import 'package:ssm/features/pharmacy/domain/repos/pharmacy_repository.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_order_cubit.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_order_state.dart';

import '../../helpers/fake_catalog_repository.dart';
import '../../helpers/fake_maps_repository.dart';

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

class _FakePharmacyRepository implements PharmacyRepository {
  PharmacyRequestDraft? submitted;
  Either<Failure, PharmacyRequestReceipt> submitAnswer =
      const Right<Failure, PharmacyRequestReceipt>(
        PharmacyRequestReceipt(id: 12, orderId: 100206),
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
    PhotoSource source,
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
  late FakeMapsRepository maps;
  late _FakePharmacyRepository pharmacy;
  late PharmacyOrderCubit cubit;
  late List<PharmacyNotice> notices;
  late StreamSubscription<PharmacyOrderState> subscription;

  setUp(() {
    catalog = FakeCatalogRepository();
    location = _FakeLocationRepository();
    maps = FakeMapsRepository();
    pharmacy = _FakePharmacyRepository();
    cubit = PharmacyOrderCubit(
      pharmacyRepository: pharmacy,
      catalogRepository: catalog,
      locationRepository: location,
      mapsRepository: maps,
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

  /// Loads pharmacies [4, 5].
  Future<void> loadOptions() async {
    final Future<void> load = cubit.loadOptions();
    catalog.storeCalls.last.succeed(storesPage(<int>[4, 5], total: 2));
    await load;
  }

  /// The GPS fix, named by the map.
  Future<void> locate() async {
    final Future<void> located = cubit.useCurrentLocation();
    await _settle();
    maps.geocodeCalls.last.complete(
      const Right<Failure, String>('Al Olaya, Riyadh'),
    );
    await located;
  }

  Store pharmacyStore(int id) => (cubit.state.options as PharmacyOptionsLoaded)
      .pharmacies
      .firstWhere((Store store) => store.id == id);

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

  test('a request can be sent when the pharmacies list failed', () async {
    final Future<void> load = cubit.loadOptions();
    catalog.storeCalls.single.fail(const NetworkFailure());
    await load;
    await locate();

    await cubit.submit('Vitamin D');

    expect(cubit.state.options, const PharmacyOptionsError(NetworkFailure()));
    expect(pharmacy.submitted, isNotNull);
  });

  // -------------------------------------------------------------------------
  // GPS / location
  // -------------------------------------------------------------------------

  test('the GPS fix is ready once the map names it', () async {
    await locate();

    expect(
      cubit.state.delivery,
      const DeliverySpotReady(
        DeliverySpot(address: 'Al Olaya, Riyadh', location: _gpsPoint),
        DeliveryPointSource.currentLocation,
      ),
    );
  });

  test('a spot the map cannot name goes by its coordinates', () async {
    final Future<void> located = cubit.useCurrentLocation();
    await _settle();
    maps.geocodeCalls.single.complete(
      const Left<Failure, String>(NetworkFailure()),
    );
    await located;

    expect(cubit.state.delivery.spot?.address, '24.71, 46.68');
  });

  test('GPS LocationFailure leaves delivery DeliveryPointFailed', () async {
    location.answer = const Left<Failure, GeoPoint>(
      LocationFailure(reason: LocationFailureReason.serviceDisabled),
    );

    await cubit.useCurrentLocation();

    expect(cubit.state.delivery, isA<DeliveryPointFailed>());
  });

  test('a named map pin is used as it is, without a lookup', () async {
    await cubit.usePin(
      const ResolvedPlace(point: _pinPoint, address: 'Turbah Mall'),
    );

    expect(
      cubit.state.delivery,
      const DeliverySpotReady(
        DeliverySpot(address: 'Turbah Mall', location: _pinPoint),
        DeliveryPointSource.mapPin,
      ),
    );
    expect(maps.geocodes, isEmpty);
  });

  test('a slow GPS answer does not replace a pin dropped since', () async {
    final Completer<void> gps = Completer<void>();
    location.gate = gps;
    final Future<void> slow = cubit.useCurrentLocation();
    await cubit.usePin(
      const ResolvedPlace(point: _pinPoint, address: 'Turbah Mall'),
    );

    gps.complete();
    await slow;

    expect(cubit.state.delivery.spot?.location, _pinPoint);
  });

  // -------------------------------------------------------------------------
  // submit — validation
  // -------------------------------------------------------------------------

  test('submit without a location reports noDeliveryLocation', () async {
    await cubit.submit('Vitamin D');
    await _settle();

    expect(
      notices.single,
      const PharmacyIncomplete(1, PharmacyRequestIssue.noDeliveryLocation),
    );
    expect(pharmacy.submitted, isNull);
  });

  test('needs a text or a photo to submit', () async {
    await locate();

    await cubit.submit('   ');
    await _settle();

    expect(
      notices.single,
      const PharmacyIncomplete(1, PharmacyRequestIssue.noContent),
    );
  });

  // -------------------------------------------------------------------------
  // submit — draft construction
  // -------------------------------------------------------------------------

  test('no pharmacy is needed', () async {
    await locate();

    await cubit.submit('  Vitamin D  ');

    expect(
      pharmacy.submitted,
      const PharmacyRequestDraft(
        requestText: 'Vitamin D',
        deliveryAddress: 'Al Olaya, Riyadh',
        location: _gpsPoint,
      ),
    );
    expect(
      cubit.state.receipt,
      const PharmacyRequestReceipt(id: 12, orderId: 100206),
    );
    expect(cubit.state.submitting, isFalse);
  });

  test('a typed pharmacy name goes with the request', () async {
    await locate();

    await cubit.submit('Vitamin D', pharmacyName: ' Al Nahdi ');

    expect(pharmacy.submitted?.pharmacyName, 'Al Nahdi');
    expect(pharmacy.submitted?.pharmacyStoreId, isNull);
  });

  test('a pharmacy from the list wins over a typed name', () async {
    await loadOptions();
    await locate();
    cubit.selectPharmacy(pharmacyStore(4));

    await cubit.submit('Vitamin D', pharmacyName: 'Al Nahdi');

    expect(pharmacy.submitted?.pharmacyStoreId, 4);
    expect(pharmacy.submitted?.pharmacyName, isNull);
  });

  test('a removed pharmacy is not sent', () async {
    await loadOptions();
    await locate();
    cubit
      ..selectPharmacy(pharmacyStore(4))
      ..selectPharmacy(null);

    await cubit.submit('Vitamin D');

    expect(pharmacy.submitted?.pharmacyStoreId, isNull);
  });

  test('submit names the recipient when someone else receives it', () async {
    await locate();
    cubit.setRecipient(
      const DeliveryRecipient(name: 'Ali Hassan', phone: '+966500000001'),
    );

    await cubit.submit('Vitamin D');

    expect(pharmacy.submitted?.recipientName, 'Ali Hassan');
    expect(pharmacy.submitted?.recipientPhone, '+966500000001');
  });

  test('a photo alone is enough to submit', () async {
    await locate();
    pharmacy.pickAnswer = const Right<Failure, PrescriptionImage?>(_photo);
    await cubit.pickPrescription(PhotoSource.gallery);

    await cubit.submit('');

    expect(pharmacy.submitted?.prescription, _photo);
    expect(pharmacy.submitted?.requestText, isNull);
  });

  test('a sent request is not sent twice', () async {
    await locate();
    await cubit.submit('Vitamin D');
    pharmacy.submitted = null;

    await cubit.submit('Vitamin D');

    expect(pharmacy.submitted, isNull);
  });

  test('a refused request keeps the form and reports why', () async {
    await locate();
    pharmacy.submitAnswer = const Left<Failure, PharmacyRequestReceipt>(
      ServerFailure(message: 'Outside every zone'),
    );

    await cubit.submit('Vitamin D');
    await _settle();

    expect(cubit.state.receipt, isNull);
    expect(cubit.state.delivery.spot, isNotNull);
    expect(
      notices.single,
      const PharmacyActionFailed(
        1,
        ServerFailure(message: 'Outside every zone'),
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

    await cubit.pickPrescription(PhotoSource.camera);

    expect(cubit.state.prescription, isNull);
    await _settle();
    expect(
      notices.single,
      const PrescriptionRejected(1, PrescriptionImageIssue.unsupportedType),
    );
  });

  test('a cancelled pick changes nothing', () async {
    await cubit.pickPrescription(PhotoSource.gallery);

    expect(cubit.state.prescription, isNull);
    expect(cubit.state.picking, isFalse);
    await _settle();
    expect(notices, isEmpty);
  });

  test('a camera that will not open is reported', () async {
    pharmacy.pickAnswer = const Left<Failure, PrescriptionImage?>(
      MediaPickerFailure(),
    );

    await cubit.pickPrescription(PhotoSource.camera);
    await _settle();

    expect(notices.single, const PharmacyActionFailed(1, MediaPickerFailure()));
  });

  test('removing the photo detaches it', () async {
    pharmacy.pickAnswer = const Right<Failure, PrescriptionImage?>(_photo);
    await cubit.pickPrescription(PhotoSource.gallery);

    cubit.removePrescription();

    expect(cubit.state.prescription, isNull);
  });
}
