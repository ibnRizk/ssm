import 'package:equatable/equatable.dart';

import '../../../../core/delivery/delivery_point.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../domain/entities/order_quote.dart';
import '../../domain/entities/order_request.dart';

class CheckoutState extends Equatable {
  /// Where the order goes — a fresh GPS fix or map pin, every checkout.
  final DeliveryPointStatus delivery;

  /// Someone other than the customer receives it; null for the customer.
  final DeliveryRecipient? recipient;

  /// The server's price breakdown for the current cart and location. The
  /// order can only be placed once it's [CheckoutQuoteReady].
  final CheckoutQuote quote;

  /// What the customer picked; see [paysOnline] for what applies.
  final OrderPaymentMethod paymentMethod;
  final bool placing;

  /// Set once the order is placed — the screen moves on to tracking.
  final PlacedOrder? placedOrder;

  /// One-shot feedback; see [CheckoutNotice].
  final CheckoutNotice? notice;

  const CheckoutState({
    this.delivery = const DeliveryPointLocating(),
    this.recipient,
    this.quote = const CheckoutQuotePending(),
    this.paymentMethod = OrderPaymentMethod.cashOnDelivery,
    this.placing = false,
    this.placedOrder,
    this.notice,
  });

  /// The checked location; null while locating or after a failure.
  DeliveryPoint? get deliveryPoint => delivery.point;

  /// A free order has nothing to pay online.
  bool get canPayOnline => switch (quote) {
    CheckoutQuoteReady(:final OrderQuote quote) => quote.total > 0,
    _ => true,
  };

  bool get paysOnline =>
      paymentMethod == OrderPaymentMethod.online && canPayOnline;

  /// Every change clears [notice] unless a new one is passed.
  /// [recipient] is a function so it can be cleared back to null.
  CheckoutState copyWith({
    DeliveryPointStatus? delivery,
    DeliveryRecipient? Function()? recipient,
    CheckoutQuote? quote,
    OrderPaymentMethod? paymentMethod,
    bool? placing,
    PlacedOrder? placedOrder,
    CheckoutNotice? notice,
  }) => CheckoutState(
    delivery: delivery ?? this.delivery,
    recipient: recipient == null ? this.recipient : recipient(),
    quote: quote ?? this.quote,
    paymentMethod: paymentMethod ?? this.paymentMethod,
    placing: placing ?? this.placing,
    placedOrder: placedOrder ?? this.placedOrder,
    notice: notice,
  );

  @override
  List<Object?> get props => [
    delivery,
    recipient,
    quote,
    paymentMethod,
    placing,
    placedOrder,
    notice,
  ];
}

sealed class CheckoutQuote extends Equatable {
  const CheckoutQuote();

  @override
  List<Object?> get props => [];
}

/// Waiting for the cart or the location — nothing to quote yet.
final class CheckoutQuotePending extends CheckoutQuote {
  const CheckoutQuotePending();
}

final class CheckoutQuoteLoading extends CheckoutQuote {
  const CheckoutQuoteLoading();
}

/// Can't be quoted until the customer fixes [issue] (e.g. sets a
/// location).
final class CheckoutQuoteUnavailable extends CheckoutQuote {
  final CheckoutIssue issue;

  const CheckoutQuoteUnavailable(this.issue);

  @override
  List<Object?> get props => [issue];
}

final class CheckoutQuoteReady extends CheckoutQuote {
  final OrderQuote quote;

  /// What [quote] was computed for; the order is placed with the same.
  final double distanceKm;

  const CheckoutQuoteReady(this.quote, {required this.distanceKm});

  @override
  List<Object?> get props => [quote, distanceKm];
}

/// The quote call failed — retryable.
final class CheckoutQuoteError extends CheckoutQuote {
  final Failure failure;

  const CheckoutQuoteError(this.failure);

  @override
  List<Object?> get props => [failure];
}

/// Feedback that isn't part of the form. [seq] makes each notice distinct,
/// so the same one twice still fires the listener.
sealed class CheckoutNotice extends Equatable {
  final int seq;

  const CheckoutNotice(this.seq);

  @override
  List<Object?> get props => [seq];
}

/// Nothing was sent — see [CheckoutIssue].
final class CheckoutIncomplete extends CheckoutNotice {
  final CheckoutIssue issue;

  const CheckoutIncomplete(super.seq, this.issue);

  @override
  List<Object?> get props => [seq, issue];
}

/// The order was refused or couldn't be sent. Refusals are
/// [ForbiddenFailure]s carrying an `OrderRefusalCode`.
final class CheckoutFailed extends CheckoutNotice {
  final Failure failure;

  /// The refused order was to be paid online — cash limits don't explain it.
  final bool online;

  const CheckoutFailed(super.seq, this.failure, {this.online = false});

  @override
  List<Object?> get props => [seq, failure, online];
}
