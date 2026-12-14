import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/media/photo_picker_data_source.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/store_requests/data/datasources/store_requests_remote_data_source.dart';
import 'package:ssm/features/store_requests/data/repos/store_requests_repository_impl.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';

// ---------------------------------------------------------------------------
// Hand-written fakes
// ---------------------------------------------------------------------------

class _FakeRemote implements StoreRequestsRemoteDataSource {
  Object? error;

  @override
  Future<StoreRequestReceipt> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  }) async {
    if (error case final Object e) throw e;
    return const StoreRequestReceipt(id: 51);
  }

  @override
  Future<StoreRequestDetails> getRequest(int requestId) async {
    if (error case final Object e) throw e;
    return const StoreRequestDetails(
      id: 51,
      status: StoreRequestStatus.pending,
    );
  }

  @override
  Future<Uint8List> getImage(int requestId, int index) async {
    if (error case final Object e) throw e;
    return Uint8List.fromList(<int>[1, 2, 3]);
  }

  @override
  Future<StoreQuoteAcceptance> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) async {
    if (error case final Object e) throw e;
    return const StoreQuoteAcceptance(orderId: 100);
  }

  String? lastRejectReason;

  @override
  Future<void> rejectQuote(int requestId, {String? reason}) async {
    lastRejectReason = reason;
    if (error case final Object e) throw e;
  }

  int? lastPage;
  int? lastLimit;

  @override
  Future<StoreRequestsPage> getRequests({
    required int page,
    required int limit,
  }) async {
    lastPage = page;
    lastLimit = limit;
    if (error case final Object e) throw e;
    return const StoreRequestsPage(
      requests: <StoreRequestDetails>[
        StoreRequestDetails(id: 9, status: StoreRequestStatus.pending),
      ],
      totalSize: 1,
    );
  }

  @override
  Future<void> cancel(int requestId) async {
    if (error case final Object e) throw e;
  }
}

class _FakePicker implements PhotoPickerDataSource {
  List<PickedPhoto> answer = const <PickedPhoto>[];
  int? lastLimit;

  @override
  Future<List<PickedPhoto>> pick(
    PhotoSource source, {
    required int limit,
  }) async {
    lastLimit = limit;
    return answer;
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const StoreRequestDraft _draft = StoreRequestDraft(
  storeId: 26,
  deliveryAddress: 'Olaya, Riyadh',
  location: GeoPoint(latitude: 24.71, longitude: 46.68),
);

void main() {
  late _FakeRemote remote;
  late _FakePicker picker;
  late StoreRequestsRepositoryImpl sut;

  setUp(() {
    remote = _FakeRemote();
    picker = _FakePicker();
    sut = StoreRequestsRepositoryImpl(remote: remote, photoPicker: picker);
  });

  group('submit', () {
    test('returns Right(receipt) on success', () async {
      final Either<Failure, StoreRequestReceipt> result = await sut.submit(
        _draft,
        idempotencyKey: 'key-1',
      );

      expect(
        result,
        const Right<Failure, StoreRequestReceipt>(StoreRequestReceipt(id: 51)),
      );
    });

    test('maps ServerException to Left(ServerFailure)', () async {
      remote.error = const ServerException(message: 'store not active');

      final Either<Failure, StoreRequestReceipt> result = await sut.submit(
        _draft,
        idempotencyKey: 'key-1',
      );

      expect(
        result,
        const Left<Failure, StoreRequestReceipt>(
          ServerFailure(message: 'store not active'),
        ),
      );
    });
  });

  group('getRequests', () {
    test('pages 15 at a time by default and returns the page', () async {
      final Either<Failure, StoreRequestsPage> result = await sut.getRequests(
        page: 2,
      );

      expect(remote.lastPage, 2);
      expect(remote.lastLimit, 15);
      expect(
        result.getOrElse(() => throw StateError('left')).requests.single.id,
        9,
      );
    });

    test('maps a NotFoundException to Left(NotFoundFailure)', () async {
      remote.error = const NotFoundException();

      final Either<Failure, StoreRequestsPage> result = await sut.getRequests(
        page: 1,
      );

      expect(
        result.fold((Failure f) => f, (_) => null),
        isA<NotFoundFailure>(),
      );
    });
  });

  group('rejectQuote', () {
    test('passes the reason through', () async {
      final Either<Failure, Unit> result = await sut.rejectQuote(
        51,
        reason: 'Too expensive',
      );

      expect(result, const Right<Failure, Unit>(unit));
      expect(remote.lastRejectReason, 'Too expensive');
    });

    test('maps a 422 quote_not_actionable to a coded ServerFailure', () async {
      remote.error = const ServerException(
        code: 'store_request_quote_not_actionable',
      );

      final Either<Failure, Unit> result = await sut.rejectQuote(51);

      expect(
        result,
        const Left<Failure, Unit>(
          ServerFailure(code: 'store_request_quote_not_actionable'),
        ),
      );
    });
  });

  group('getImage', () {
    test('returns Right(bytes) on success', () async {
      final Either<Failure, Uint8List> result = await sut.getImage(51, 0);

      expect(result.isRight(), isTrue);
    });
  });

  group('pickPhotos', () {
    test('delegates to PhotoPickerDataSource with the given limit', () async {
      picker.answer = <PickedPhoto>[
        const PickedPhoto(
          path: '/tmp/a.jpg',
          fileName: 'a.jpg',
          sizeBytes: 100,
        ),
      ];

      final Either<Failure, List<PickedPhoto>> result = await sut.pickPhotos(
        PhotoSource.gallery,
        limit: 2,
      );

      expect(picker.lastLimit, 2);
      expect(result.isRight(), isTrue);
      result.fold(
        (_) {},
        (List<PickedPhoto> photos) => expect(photos, hasLength(1)),
      );
    });

    test('maps MediaPickerException to Left(MediaPickerFailure)', () async {
      final StoreRequestsRepositoryImpl repo = StoreRequestsRepositoryImpl(
        remote: remote,
        photoPicker: _ThrowingPicker(),
      );

      final Either<Failure, List<PickedPhoto>> result = await repo.pickPhotos(
        PhotoSource.gallery,
        limit: 1,
      );

      expect(
        result,
        const Left<Failure, List<PickedPhoto>>(MediaPickerFailure()),
      );
    });
  });
}

/// A picker that always throws [MediaPickerException].
class _ThrowingPicker implements PhotoPickerDataSource {
  @override
  Future<List<PickedPhoto>> pick(
    PhotoSource source, {
    required int limit,
  }) async {
    throw const MediaPickerException();
  }
}
