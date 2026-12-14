import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/media/photo_picker_data_source.dart';
import '../../../../core/media/picked_photo.dart';
import '../../domain/entities/store_request.dart';
import '../../domain/entities/store_request_details.dart';
import '../../domain/repos/store_requests_repository.dart';
import '../datasources/store_requests_remote_data_source.dart';

class StoreRequestsRepositoryImpl implements StoreRequestsRepository {
  final StoreRequestsRemoteDataSource remote;
  final PhotoPickerDataSource photoPicker;

  const StoreRequestsRepositoryImpl({
    required this.remote,
    required this.photoPicker,
  });

  @override
  Future<Either<Failure, StoreRequestsPage>> getRequests({
    required int page,
    int limit = StoreRequestsRepository.pageSize,
  }) => safeApiCall(() => remote.getRequests(page: page, limit: limit));

  @override
  Future<Either<Failure, StoreRequestReceipt>> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  }) => safeApiCall(() => remote.submit(draft, idempotencyKey: idempotencyKey));

  @override
  Future<Either<Failure, StoreRequestDetails>> getRequest(int requestId) =>
      safeApiCall(() => remote.getRequest(requestId));

  @override
  Future<Either<Failure, Uint8List>> getImage(int requestId, int index) =>
      safeApiCall(() => remote.getImage(requestId, index));

  @override
  Future<Either<Failure, StoreQuoteAcceptance>> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) => safeApiCall(
    () => remote.acceptQuote(requestId, idempotencyKey: idempotencyKey),
  );

  @override
  Future<Either<Failure, Unit>> rejectQuote(int requestId, {String? reason}) =>
      safeApiCall(() async {
        await remote.rejectQuote(requestId, reason: reason);
        return unit;
      });

  @override
  Future<Either<Failure, Unit>> cancel(int requestId) => safeApiCall(() async {
    await remote.cancel(requestId);
    return unit;
  });

  @override
  Future<Either<Failure, List<PickedPhoto>>> pickPhotos(
    PhotoSource source, {
    required int limit,
  }) => safeApiCall(() => photoPicker.pick(source, limit: limit));
}
