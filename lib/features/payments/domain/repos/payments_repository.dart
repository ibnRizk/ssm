import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../entities/online_payment.dart';

/// `errors[0].code` values of the payment endpoints, as [ServerFailure.code].
abstract final class PaymentErrorCode {
  /// 422: not waiting for a payment — already paid, cancelled, its quote
  /// expired, or not this customer's.
  static const String notPayable = 'not_payable';

  /// 503: switched off in the admin panel.
  static const String unavailable = 'online_payment_unavailable';

  /// 502: Moyasar didn't answer; worth another try.
  static const String gatewayError = 'gateway_error';
}

/// Online payment through Moyasar. Needs the customer's token — guests
/// can't pay online.
abstract class PaymentsRepository {
  /// A link to pay [request]. Asking again while one is open answers the
  /// same link, so a retry never creates a second payment.
  Future<Either<Failure, OnlinePayment>> createPayment(PaymentRequest request);

  /// The payment's real status: the server asks Moyasar itself.
  Future<Either<Failure, OnlinePayment>> getPayment(String paymentId);

  /// Whether the admin has online payment switched on.
  Future<Either<Failure, bool>> isOnlinePaymentEnabled();
}
