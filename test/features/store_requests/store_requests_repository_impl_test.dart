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
    return const StoreRequestDetails(id: 51, status: StoreRequestStatus.pending);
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

  @override
  Future<void> rejectQuote(int requestId) async {
    if (error case final Object e) throw e;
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
  Future<List<PickedPhoto>> pick(PhotoSource source, {required int limit}) async {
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
      final Either<Failure, StoreRequestReceipt> result =
          await sut.submit(_draft, idempotencyKey: 'key-1');

      expect(result, const Right<Failure, StoreRequestReceipt>(StoreRequestReceipt(id: 51)));
    });

    test('maps ServerException to Left(ServerFailure)', () async {
      remote.error = const ServerException(message: 'store not active');

      final Either<Failure, StoreRequestReceipt> result =
          await sut.submit(_draft, idempotencyKey: 'key-1');

      expect(
        result,
        const Left<Failure, StoreRequestReceipt>(
          ServerFailure(message: 'store not active'),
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
        const PickedPhoto(path: '/tmp/a.jpg', fileName: 'a.jpg', sizeBytes: 100),
      ];

      final Either<Failure, List<PickedPhoto>> result =
          await sut.pickPhotos(PhotoSource.gallery, limit: 2);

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

      final Either<Failure, List<PickedPhoto>> result =
          await repo.pickPhotos(PhotoSource.gallery, limit: 1);

      expect(result, const Left<Failure, List<PickedPhoto>>(MediaPickerFailure()));
    });
  });
}

/// A picker that always throws [MediaPickerException].
class _ThrowingPicker implements PhotoPickerDataSource {
  @override
  Future<List<PickedPhoto>> pick(PhotoSource source, {required int limit}) async {
    throw const MediaPickerException();
  }
}
