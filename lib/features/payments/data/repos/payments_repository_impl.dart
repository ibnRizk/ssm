import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/online_payment.dart';
import '../../domain/repos/payments_repository.dart';
import '../datasources/payments_remote_data_source.dart';

class PaymentsRepositoryImpl implements PaymentsRepository {
  final PaymentsRemoteDataSource remote;

  const PaymentsRepositoryImpl({required this.remote});

  @override
  Future<Either<Failure, OnlinePayment>> createPayment(
    PaymentRequest request,
  ) => safeApiCall(() => remote.createPayment(request));

  @override
  Future<Either<Failure, OnlinePayment>> getPayment(String paymentId) =>
      safeApiCall(() => remote.getPayment(paymentId));

  @override
  Future<Either<Failure, bool>> isOnlinePaymentEnabled() =>
      safeApiCall(remote.isOnlinePaymentEnabled);
}
