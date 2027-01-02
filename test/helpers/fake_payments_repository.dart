import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/payments/domain/repos/payments_repository.dart';

/// Answers in order; the last answer repeats.
class FakePaymentsRepository implements PaymentsRepository {
  List<Either<Failure, OnlinePayment>> created =
      <Either<Failure, OnlinePayment>>[];
  List<Either<Failure, OnlinePayment>> statuses =
      <Either<Failure, OnlinePayment>>[];
  Either<Failure, bool> enabled = const Right<Failure, bool>(true);

  /// Hold the answers while set.
  Completer<void>? createGate;
  Completer<void>? statusGate;

  final List<PaymentRequest> createRequests = <PaymentRequest>[];
  final List<String> statusRequests = <String>[];

  @override
  Future<Either<Failure, OnlinePayment>> createPayment(
    PaymentRequest request,
  ) async {
    createRequests.add(request);
    final int i = createRequests.length - 1;
    await createGate?.future;
    return created[i < created.length ? i : created.length - 1];
  }

  @override
  Future<Either<Failure, OnlinePayment>> getPayment(String paymentId) async {
    statusRequests.add(paymentId);
    final int i = statusRequests.length - 1;
    await statusGate?.future;
    return statuses[i < statuses.length ? i : statuses.length - 1];
  }

  @override
  Future<Either<Failure, bool>> isOnlinePaymentEnabled() async => enabled;
}
