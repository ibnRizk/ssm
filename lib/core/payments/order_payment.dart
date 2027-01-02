/// How an order's payment is spelled by the backend (`payment_method`,
/// `payment_status`) — shared by checkout, tracking and the orders list.
abstract final class OrderPaymentWire {
  static const String cashOnDelivery = 'cash_on_delivery';

  /// Paid online through Moyasar.
  static const String online = 'digital_payment';

  static const String paid = 'paid';
  static const Set<String> _unpaid = <String>{'unpaid', 'pending'};

  /// The customer chose to pay online and hasn't yet: the store doesn't see
  /// the order until they do. A missing [status] is never read as unpaid —
  /// asking for money again needs the server to say so.
  static bool awaitsOnlinePayment({String? method, String? status}) =>
      method?.toLowerCase() == online &&
      _unpaid.contains(status?.toLowerCase());
}
