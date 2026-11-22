import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/pharmacy_request_details.dart';
import '../../domain/repos/pharmacy_requests_repository.dart';
import '../datasources/pharmacy_requests_remote_data_source.dart';

class PharmacyRequestsRepositoryImpl implements PharmacyRequestsRepository {
  final PharmacyRequestsRemoteDataSource remote;

  const PharmacyRequestsRepositoryImpl({required this.remote});

  @override
  Future<Either<Failure, PharmacyRequestDetails>> getRequest(int requestId) =>
      safeApiCall(() => remote.getRequest(requestId));

  @override
  Future<Either<Failure, Uint8List>> getPrescription(int requestId) =>
      safeApiCall(() => remote.getPrescription(requestId));

  @override
  Future<Either<Failure, PharmacyQuoteAcceptance>> acceptQuote(int requestId) =>
      safeApiCall(() => remote.acceptQuote(requestId));

  @override
  Future<Either<Failure, Unit>> rejectQuote(int requestId) =>
      safeApiCall(() async {
        await remote.rejectQuote(requestId);
        return unit;
      });
}
