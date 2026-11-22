import 'dart:typed_data';

import '../../../../core/api/api_endpoints.dart';
import '../../../../core/api/dio_consumer.dart';
import '../../domain/entities/pharmacy_request_details.dart';
import '../models/pharmacy_request_details_model.dart';

abstract class PharmacyRequestsRemoteDataSource {
  Future<PharmacyRequestDetails> getRequest(int requestId);

  Future<Uint8List> getPrescription(int requestId);

  Future<PharmacyQuoteAcceptance> acceptQuote(int requestId);

  Future<void> rejectQuote(int requestId);
}

class PharmacyRequestsRemoteDataSourceImpl
    implements PharmacyRequestsRemoteDataSource {
  final DioConsumer consumer;

  const PharmacyRequestsRemoteDataSourceImpl({required this.consumer});

  @override
  Future<PharmacyRequestDetails> getRequest(int requestId) async =>
      PharmacyRequestDetailsModel.fromJson(
        await consumer.get(ApiEndpoints.pharmacyRequest(requestId)),
      );

  @override
  Future<Uint8List> getPrescription(int requestId) =>
      consumer.getBytes(ApiEndpoints.pharmacyRequestPrescription(requestId));

  @override
  Future<PharmacyQuoteAcceptance> acceptQuote(int requestId) async =>
      PharmacyRequestDetailsModel.acceptanceFromJson(
        await consumer.post(
          ApiEndpoints.pharmacyRequestAcceptQuote(requestId),
          body: const <String, dynamic>{},
        ),
      );

  @override
  Future<void> rejectQuote(int requestId) => consumer.post(
    ApiEndpoints.pharmacyRequestRejectQuote(requestId),
    body: const <String, dynamic>{},
  );
}
