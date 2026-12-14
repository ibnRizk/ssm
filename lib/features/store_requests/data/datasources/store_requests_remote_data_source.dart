import 'dart:typed_data';

import '../../../../core/api/api_endpoints.dart';
import '../../../../core/api/dio_consumer.dart';
import '../../domain/entities/store_request.dart';
import '../../domain/entities/store_request_details.dart';
import '../models/requests/store_request_form.dart';
import '../models/store_request_models.dart';

abstract class StoreRequestsRemoteDataSource {
  Future<StoreRequestsPage> getRequests({
    required int page,
    required int limit,
  });

  Future<StoreRequestReceipt> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  });

  Future<StoreRequestDetails> getRequest(int requestId);

  Future<Uint8List> getImage(int requestId, int index);

  Future<StoreQuoteAcceptance> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  });

  Future<void> rejectQuote(int requestId, {String? reason});

  Future<void> cancel(int requestId);
}

class StoreRequestsRemoteDataSourceImpl
    implements StoreRequestsRemoteDataSource {
  final DioConsumer consumer;

  const StoreRequestsRemoteDataSourceImpl({required this.consumer});

  static const String idempotencyHeader = 'Idempotency-Key';

  /// Up to three 10 MB photos on a slow mobile link; past this the upload
  /// fails as a timeout (outcome unknown, so the retry reuses the key).
  static const Duration uploadTimeout = Duration(seconds: 90);

  /// `?limit=15&page=1`. The page number also goes as `offset`, which the
  /// backend's other customer lists page by (and echoes back), so either
  /// reading pages the same.
  @override
  Future<StoreRequestsPage> getRequests({
    required int page,
    required int limit,
  }) async => StoreRequestModels.pageFromJson(
    await consumer.get(
      ApiEndpoints.storeRequests,
      queryParameters: <String, dynamic>{
        'limit': limit,
        'page': page,
        'offset': page,
      },
    ),
  );

  /// Answers 201 — Dio treats any 2xx as success. Dio sets the multipart
  /// content type (with its boundary) itself for form data.
  @override
  Future<StoreRequestReceipt> submit(
    StoreRequestDraft draft, {
    required String idempotencyKey,
  }) async => StoreRequestModels.receiptFromJson(
    await consumer.post(
      ApiEndpoints.storeRequests,
      formData: await StoreRequestForm(draft).toFormData(),
      headers: <String, String>{idempotencyHeader: idempotencyKey},
      sendTimeout: uploadTimeout,
    ),
  );

  @override
  Future<StoreRequestDetails> getRequest(int requestId) async =>
      StoreRequestModels.detailsFromJson(
        await consumer.get(ApiEndpoints.storeRequest(requestId)),
      );

  @override
  Future<Uint8List> getImage(int requestId, int index) =>
      consumer.getBytes(ApiEndpoints.storeRequestImage(requestId, index));

  @override
  Future<StoreQuoteAcceptance> acceptQuote(
    int requestId, {
    required String idempotencyKey,
  }) async => StoreRequestModels.acceptanceFromJson(
    await consumer.post(
      ApiEndpoints.storeRequestAcceptQuote(requestId),
      body: const <String, dynamic>{},
      headers: <String, String>{idempotencyHeader: idempotencyKey},
    ),
  );

  @override
  Future<void> rejectQuote(int requestId, {String? reason}) => consumer.post(
    ApiEndpoints.storeRequestRejectQuote(requestId),
    body: <String, dynamic>{'reason': ?reason},
  );

  @override
  Future<void> cancel(int requestId) => consumer.post(
    ApiEndpoints.storeRequestCancel(requestId),
    body: const <String, dynamic>{},
  );
}
