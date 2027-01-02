import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/online_payment.dart';
import '../../domain/repos/payments_repository.dart';

sealed class PaymentState extends Equatable {
  const PaymentState();

  /// What leaving the screen now means to whoever opened it.
  PaymentResult get result;

  @override
  List<Object?> get props => [];
}

/// Asking the server for the link.
final class PaymentStarting extends PaymentState {
  const PaymentStarting();

  @override
  PaymentResult get result => const PaymentResult(PaymentOutcome.notPaid);
}

/// No link — nothing was paid.
final class PaymentStartFailed extends PaymentState {
  final Failure failure;

  const PaymentStartFailed(this.failure);

  String? get _code => switch (failure) {
    ServerFailure(:final String? code) => code,
    _ => null,
  };

  bool get isNotPayable => _code == PaymentErrorCode.notPayable;
  bool get isUnavailable => _code == PaymentErrorCode.unavailable;
  bool get isGatewayError => _code == PaymentErrorCode.gatewayError;

  /// Asking again can't change a [isNotPayable] or [isUnavailable] answer.
  bool get canRetry => !isNotPayable && !isUnavailable;

  @override
  PaymentResult get result => PaymentResult(
    isNotPayable
        ? PaymentOutcome.notPayable
        : isUnavailable
        ? PaymentOutcome.unavailable
        : PaymentOutcome.notPaid,
  );

  @override
  List<Object?> get props => [failure];
}

/// Moyasar's page is on screen.
final class PaymentOpen extends PaymentState {
  final OnlinePayment payment;

  const PaymentOpen(this.payment);

  @override
  PaymentResult get result => const PaymentResult(PaymentOutcome.unconfirmed);

  @override
  List<Object?> get props => [payment];
}

/// Asking the server what really happened.
final class PaymentVerifying extends PaymentState {
  final OnlinePayment payment;

  const PaymentVerifying(this.payment);

  @override
  PaymentResult get result => const PaymentResult(PaymentOutcome.unconfirmed);

  @override
  List<Object?> get props => [payment];
}

final class PaymentPaid extends PaymentState {
  final OnlinePayment payment;

  const PaymentPaid(this.payment);

  @override
  PaymentResult get result =>
      PaymentResult(PaymentOutcome.paid, orderId: payment.orderId);

  @override
  List<Object?> get props => [payment];
}

/// The server says the payment failed.
final class PaymentFailed extends PaymentState {
  final OnlinePayment payment;

  const PaymentFailed(this.payment);

  @override
  PaymentResult get result => const PaymentResult(PaymentOutcome.notPaid);

  @override
  List<Object?> get props => [payment];
}

/// Still no answer after asking for a while. The customer may have paid, so
/// this is never worded as a failure.
final class PaymentUnconfirmed extends PaymentState {
  final OnlinePayment payment;

  const PaymentUnconfirmed(this.payment);

  @override
  PaymentResult get result => const PaymentResult(PaymentOutcome.unconfirmed);

  @override
  List<Object?> get props => [payment];
}

/// The customer closed the page and the server confirmed nothing was paid —
/// the screen closes itself.
final class PaymentLeft extends PaymentState {
  const PaymentLeft();

  @override
  PaymentResult get result => const PaymentResult(PaymentOutcome.notPaid);
}
