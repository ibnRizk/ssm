import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_repository.dart';
import 'package:ssm/core/delivery/delivery_point_status.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/location_repository.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/catalog/domain/entities/store.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/store_requests/domain/repos/store_requests_repository.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_request_form_cubit.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_request_form_state.dart';

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

const Store _store = Store(id: 26, name: 'Fresh');
const GeoPoint _gpsPoint = GeoPoint(
  latitude: 24.71,
  longitude: 46.68,
);
const GeoPoint _pinPoint = GeoPoint(
  latitude: 24.72,
  longitude: 46.69,
);

const PickedPhoto _goodPhoto = PickedPhoto(
  path: '/tmp/good.jpg',
  fileName: 'good.jpg',
  sizeBytes: 1024,
);

final PickedPhoto _tooLargePhoto = PickedPhoto(
  path: '/tmp/big.jpg',
  fileName: 'big.jpg',
  sizeBytes: StoreRequestDraft.maxPhotoBytes + 1,
);

const PickedPhoto _badTypePhoto = PickedPhoto(
  path: '/tmp/scan.heic',
  fileName: 'scan.heic',
  sizeBytes: 100,
);

const StoreRequestReceipt _receipt = StoreRequestReceipt(
  id: 51,
);

// ---------------------------------------------------------------------------
// Hand-written fakes
// ---------------------------------------------------------------------------

class _FakeLocationRepository
    implements LocationRepository {
  Either<Failure, GeoPoint> answer =
      const Right<Failure, GeoPoint>(_gpsPoint);
  Completer<void>? gate;

  @override
  Future<Either<Failure, GeoPoint>>
  getCurrentLocation() async {
    await gate?.future;
    return answer;
  }
}

class _FakeDeliveryPointRepository
    implements DeliveryPointRepository {
  Failure? failure;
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
    if (failure != null) {
      return Left<Failure, DeliveryPoint>(failure!);
    }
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

class _FakeStoreRequestsRepository
    implements StoreRequestsRepository {
  StoreRequestDraft? submittedDraft;
  String? lastKey;
  int submitCalls = 0;
  int? lastPickLimit;

  Either<Failure, StoreRequestReceipt> submitAnswer =
      const Right<Failure, StoreRequestReceipt>(_receipt);
  Either<Failure, List<PickedPhoto>> pickAnswer =
      const Right<Failure, List<PickedPhoto>>(
        <PickedPhoto>[],
      );

  Completer<void>? submitGate;

  @override
  Future<Either<Failure, StoreRequestReceipt>> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  }) async {
    submittedDraft = draft;
    lastKey = idempotencyKey;
    submitCalls++;
    await submitGate?.future;
    return submitAnswer;
  }

  @override
  Future<Either<Failure, List<PickedPhoto>>> pickPhotos(
    PhotoSource source, {
    required int limit,
  }) async {
    lastPickLimit = limit;
    return pickAnswer;
  }

  @override
  Future<Either<Failure, StoreRequestDetails>> getRequest(
    int requestId,
  ) => throw UnimplementedError();

  @override
  Future<Either<Failure, Uint8List>> getImage(
    int requestId,
    int index,
  ) => throw UnimplementedError();

  @override
  Future<Either<Failure, StoreQuoteAcceptance>> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, Unit>> rejectQuote(
    int requestId,
  ) => throw UnimplementedError();

  @override
  Future<Either<Failure, Unit>> cancel(int requestId) =>
      throw UnimplementedError();
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

Future<void> _settle() =>
    Future<void>.delayed(Duration.zero);

void main() {
  late _FakeLocationRepository location;
  late _FakeDeliveryPointRepository deliveryPoint;
  late _FakeStoreRequestsRepository repository;
  late StoreRequestFormCubit cubit;

  setUp(() {
    location = _FakeLocationRepository();
    deliveryPoint = _FakeDeliveryPointRepository();
    repository = _FakeStoreRequestsRepository();
    cubit = StoreRequestFormCubit(
      store: _store,
      repository: repository,
      deliveryPointRepository: deliveryPoint,
      locationRepository: location,
    );
  });

  tearDown(() => cubit.close());

  /// Delivers to a GPS fix via the standard flow.
  Future<void> setUpDelivery() =>
      cubit.useCurrentLocation();

  // -------------------------------------------------------------------------
  // useCurrentLocation
  // -------------------------------------------------------------------------

  group('useCurrentLocation', () {
    test(
      'checks the GPS fix for the store and emits DeliveryPointReady(currentLocation)',
      () async {
        await cubit.useCurrentLocation();

        expect(
          cubit.state.delivery,
          isA<DeliveryPointReady>(),
        );
        expect(
          (cubit.state.delivery as DeliveryPointReady)
              .source,
          DeliveryPointSource.currentLocation,
        );
        expect(deliveryPoint.lastStoreId, _store.id);
      },
    );

    test('GPS failure emits DeliveryPointFailed', () async {
      location.answer = const Left<Failure, GeoPoint>(
        LocationFailure(
          reason: LocationFailureReason.serviceDisabled,
        ),
      );

      await cubit.useCurrentLocation();

      expect(
        cubit.state.delivery,
        isA<DeliveryPointFailed>(),
      );
    });

    test(
      'delivery-point check failure emits DeliveryPointFailed',
      () async {
        deliveryPoint.failure = const ServerFailure(
          code: deliveryOutOfZoneCode,
        );

        await cubit.useCurrentLocation();

        final DeliveryPointFailed failed =
            cubit.state.delivery as DeliveryPointFailed;
        expect(failed.outOfZone, isTrue);
      },
    );

    test(
      'a stale GPS answer is dropped when a newer call wins',
      () async {
        // Gate the first GPS call.
        final Completer<void> gpsGate = Completer<void>();
        location.gate = gpsGate;
        final Future<void> first = cubit
            .useCurrentLocation();

        // Let the second call run to completion immediately.
        location.gate = null;
        await cubit.useCurrentLocation();

        final DeliveryPointStatus afterSecond =
            cubit.state.delivery;
        expect(afterSecond, isA<DeliveryPointReady>());

        // Release the stale GPS — the guard (_locationSeq mismatch) drops it.
        gpsGate.complete();
        await first;

        expect(
          cubit.state.delivery,
          afterSecond,
          reason:
              'stale answer must not overwrite the second result',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  // usePin
  // -------------------------------------------------------------------------

  group('usePin', () {
    test(
      'checks the pin and emits DeliveryPointReady(mapPin)',
      () async {
        await cubit.usePin(_pinPoint);

        expect(
          cubit.state.delivery,
          isA<DeliveryPointReady>(),
        );
        expect(
          (cubit.state.delivery as DeliveryPointReady)
              .source,
          DeliveryPointSource.mapPin,
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  // submit — validation
  // -------------------------------------------------------------------------

  group('submit — validation', () {
    late List<StoreRequestFormNotice> notices;
    late StreamSubscription<StoreRequestFormState> sub;

    setUp(() {
      notices = <StoreRequestFormNotice>[];
      sub = cubit.stream.listen((StoreRequestFormState s) {
        if (s.notice != null) notices.add(s.notice!);
      });
    });

    tearDown(() => sub.cancel());

    test(
      'reports noDeliveryLocation when delivery is not checked',
      () async {
        // Delivery starts as Locating; point.storeId != store.id.
        await cubit.submit('milk');
        await _settle();

        expect(
          notices.single,
          const StoreRequestIncomplete(
            1,
            StoreRequestIssue.noDeliveryLocation,
          ),
        );
        expect(repository.submittedDraft, isNull);
      },
    );

    test(
      'reports noContent when text is blank and no photos',
      () async {
        await setUpDelivery();

        await cubit.submit('   ');
        await _settle();

        expect(
          notices.single,
          const StoreRequestIncomplete(
            1,
            StoreRequestIssue.noContent,
          ),
        );
      },
    );

    test(
      'a photo alone satisfies the content requirement',
      () async {
        await setUpDelivery();
        repository.pickAnswer =
            const Right<Failure, List<PickedPhoto>>(
              <PickedPhoto>[_goodPhoto],
            );
        await cubit.pickPhotos(PhotoSource.gallery);

        await cubit.submit('  ');

        expect(cubit.state.receipt, _receipt);
        expect(
          repository.submittedDraft?.requestText,
          isNull,
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  // submit — happy path and draft construction
  // -------------------------------------------------------------------------

  group('submit — draft construction', () {
    test(
      'builds draft from point; contact defaults from delivery point',
      () async {
        await setUpDelivery();

        await cubit.submit('  2 kg tomatoes  ');

        final StoreRequestDraft? d =
            repository.submittedDraft;
        expect(d?.storeId, _store.id);
        expect(d?.requestText, '2 kg tomatoes');
        expect(d?.deliveryAddress, 'Al Olaya, Riyadh');
        expect(d?.location, _gpsPoint);
        expect(d?.recipientName, 'Sara Customer');
        expect(d?.recipientPhone, '+966512345678');
        expect(cubit.state.receipt, _receipt);
        expect(cubit.state.submitting, isFalse);
      },
    );

    test(
      'recipient override replaces the delivery-point contact',
      () async {
        await setUpDelivery();
        cubit.setRecipient(
          const DeliveryRecipient(
            name: 'Ali Hassan',
            phone: '+966500000001',
          ),
        );

        await cubit.submit('milk');

        expect(
          repository.submittedDraft?.recipientName,
          'Ali Hassan',
        );
        expect(
          repository.submittedDraft?.recipientPhone,
          '+966500000001',
        );
      },
    );

    test(
      'delivery note is passed through to the draft',
      () async {
        await setUpDelivery();

        await cubit.submit(
          'milk',
          deliveryNote: 'ring bell',
        );

        expect(
          repository.submittedDraft?.deliveryNote,
          'ring bell',
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  // submit — idempotency key
  // -------------------------------------------------------------------------

  group('submit — idempotency key', () {
    int keyCount = 0;

    setUp(() {
      keyCount = 0;
      cubit = StoreRequestFormCubit(
        store: _store,
        repository: repository,
        deliveryPointRepository: deliveryPoint,
        locationRepository: location,
        newIdempotencyKey: () => 'key-${++keyCount}',
      );
    });

    test(
      'key is reused after NetworkFailure (outcome unknown)',
      () async {
        await setUpDelivery();
        repository.submitAnswer =
            const Left<Failure, StoreRequestReceipt>(
              NetworkFailure(),
            );

        await cubit.submit('milk');
        final String firstKey = repository.lastKey!;

        await cubit.submit('milk');

        expect(
          repository.lastKey,
          firstKey,
          reason: 'same key on retry',
        );
        expect(
          keyCount,
          1,
          reason: 'newIdempotencyKey called only once',
        );
      },
    );

    test(
      'new key generated after a definitive failure (code present)',
      () async {
        await setUpDelivery();
        repository.submitAnswer =
            const Left<Failure, StoreRequestReceipt>(
              ServerFailure(code: 'coordinates'),
            );

        await cubit.submit(
          'milk',
        ); // key-1 → cleared (definitive failure)
        expect(keyCount, 1);

        await cubit.submit('milk'); // key-2 generated

        expect(keyCount, 2);
        expect(repository.lastKey, 'key-2');
      },
    );
  });

  // -------------------------------------------------------------------------
  // submit — busy guard
  // -------------------------------------------------------------------------

  group('submit — busy guard', () {
    test(
      'a second submit while submitting is ignored',
      () async {
        await setUpDelivery();
        repository.submitGate = Completer<void>();

        final Future<void> first = cubit.submit('milk');
        expect(cubit.state.submitting, isTrue);

        await cubit.submit('milk'); // ignored
        expect(repository.submitCalls, 1);

        repository.submitGate!.complete();
        await first;
      },
    );
  });

  // -------------------------------------------------------------------------
  // pickPhotos
  // -------------------------------------------------------------------------

  group('pickPhotos', () {
    late List<StoreRequestFormNotice> notices;
    late StreamSubscription<StoreRequestFormState> sub;

    setUp(() {
      notices = <StoreRequestFormNotice>[];
      sub = cubit.stream.listen((StoreRequestFormState s) {
        if (s.notice != null) notices.add(s.notice!);
      });
    });

    tearDown(() => sub.cancel());

    test(
      'limit is capped at remaining slots (maxPhotos − current)',
      () async {
        // Add 1 photo first.
        repository.pickAnswer =
            const Right<Failure, List<PickedPhoto>>(
              <PickedPhoto>[_goodPhoto],
            );
        await cubit.pickPhotos(PhotoSource.gallery);

        // Now pick again — only 2 slots left.
        await cubit.pickPhotos(PhotoSource.gallery);

        expect(
          repository.lastPickLimit,
          StoreRequestDraft.maxPhotos - 1,
          reason:
              'limit = maxPhotos - photos already added',
        );
      },
    );

    test(
      'a too-large photo is rejected and kept out of the state',
      () async {
        repository.pickAnswer =
            Right<Failure, List<PickedPhoto>>(<PickedPhoto>[
              _goodPhoto,
              _tooLargePhoto,
            ]);

        await cubit.pickPhotos(PhotoSource.gallery);
        await _settle();

        expect(cubit.state.photos, <PickedPhoto>[
          _goodPhoto,
        ]);
        expect(
          notices.single,
          isA<StoreRequestPhotoRejected>(),
        );
        expect(
          (notices.single as StoreRequestPhotoRejected)
              .issue,
          PhotoIssue.tooLarge,
        );
      },
    );

    test('an unsupported-type photo is rejected', () async {
      repository.pickAnswer =
          Right<Failure, List<PickedPhoto>>(<PickedPhoto>[
            _badTypePhoto,
          ]);

      await cubit.pickPhotos(PhotoSource.gallery);
      await _settle();

      expect(cubit.state.photos, isEmpty);
      expect(
        (notices.single as StoreRequestPhotoRejected).issue,
        PhotoIssue.unsupportedType,
      );
    });

    test(
      'no notice when all photos are acceptable',
      () async {
        repository.pickAnswer =
            const Right<Failure, List<PickedPhoto>>(
              <PickedPhoto>[_goodPhoto],
            );

        await cubit.pickPhotos(PhotoSource.gallery);
        await _settle();

        expect(cubit.state.photos, <PickedPhoto>[
          _goodPhoto,
        ]);
        expect(notices, isEmpty);
      },
    );

    test(
      'a picker failure is surfaced as StoreRequestActionFailed',
      () async {
        repository.pickAnswer =
            const Left<Failure, List<PickedPhoto>>(
              MediaPickerFailure(),
            );

        await cubit.pickPhotos(PhotoSource.camera);
        await _settle();

        expect(
          notices.single,
          isA<StoreRequestActionFailed>(),
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  // removePhoto
  // -------------------------------------------------------------------------

  group('removePhoto', () {
    test(
      'removes the named photo from the state',
      () async {
        repository.pickAnswer =
            const Right<Failure, List<PickedPhoto>>(
              <PickedPhoto>[_goodPhoto],
            );
        await cubit.pickPhotos(PhotoSource.gallery);
        expect(cubit.state.photos, contains(_goodPhoto));

        cubit.removePhoto(_goodPhoto);

        expect(
          cubit.state.photos,
          isNot(contains(_goodPhoto)),
        );
      },
    );

    test('removing while submitting is ignored', () async {
      await setUpDelivery();
      repository.pickAnswer =
          const Right<Failure, List<PickedPhoto>>(
            <PickedPhoto>[_goodPhoto],
          );
      await cubit.pickPhotos(PhotoSource.gallery);
      repository.submitGate = Completer<void>();

      final Future<void> sub = cubit.submit('milk');
      cubit.removePhoto(
        _goodPhoto,
      ); // ignored while submitting

      expect(cubit.state.photos, contains(_goodPhoto));
      repository.submitGate!.complete();
      await sub;
    });
  });
}
