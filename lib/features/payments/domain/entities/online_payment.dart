import 'package:equatable/equatable.dart';

/// What can be paid online, as `type` on the wire. Pharmacy requests stay
/// cash: the medicine's price isn't known until the courier buys it.
enum PaymentSubject {
  order('order'),
  storeRequest('store_request'),
  parcel('parcel'),
  subscription('subscription');

  final String wire;

  const PaymentSubject(this.wire);

  /// A failed or expired payment cancels a store order; everything else
  /// stays waiting, and a new link can be asked for.
  bool get canRetryAfterFailure => this != order;
}

/// What the customer is about to pay for. There is deliberately no amount:
/// only the server works it out.
class PaymentRequest extends Equatable {
  final PaymentSubject subject;
  final int id;

  const PaymentRequest({required this.subject, required this.id});

  @override
  List<Object?> get props => [subject, id];
}

enum PaymentStatus {
  pending,
  paid,
  failed;

  /// Anything unknown is [pending]: never claim money moved, or didn't,
  /// on a guess.
  static PaymentStatus fromWire(String? value) =>
      switch (value?.trim().toLowerCase()) {
        'paid' => paid,
        'failed' => failed,
        _ => pending,
      };
}

/// One payment attempt, as the server sees it.
class OnlinePayment extends Equatable {
  /// `payment_id` — what the status is asked by.
  final String id;

  /// Moyasar's hosted page. Null when the server left it out (a finished
  /// payment), or it isn't a secure link.
  final Uri? url;
  final PaymentStatus status;

  /// The server's amount; shown, never sent.
  final double? amount;
  final String currency;

  /// The order this pays for — for a store request, the order it became
  /// once paid.
  final int? orderId;

  const OnlinePayment({
    required this.id,
    required this.status,
    this.url,
    this.amount,
    this.currency = 'SAR',
    this.orderId,
  });

  @override
  List<Object?> get props => [id, url, status, amount, currency, orderId];
}

/// How the payment screen was left.
enum PaymentOutcome {
  /// The server confirmed the money arrived.
  paid,

  /// The server says it isn't paid.
  notPaid,

  /// 422 `not_payable`: already paid, cancelled or expired — re-read the
  /// thing itself to know which.
  notPayable,

  /// The money may have moved but the server hasn't confirmed it. Never
  /// offer to pay another way on this.
  unconfirmed,

  /// Online payment is switched off in the admin panel.
  unavailable,
}

class PaymentResult extends Equatable {
  final PaymentOutcome outcome;

  /// See [OnlinePayment.orderId].
  final int? orderId;

  const PaymentResult(this.outcome, {this.orderId});

  bool get isPaid => outcome == PaymentOutcome.paid;

  @override
  List<Object?> get props => [outcome, orderId];
}
