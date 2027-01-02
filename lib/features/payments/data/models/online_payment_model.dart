import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/online_payment.dart';

/// `{ payment_id, payment_url, type, id, amount, currency, status,
/// order_id }` — the answer of both payment endpoints.
class OnlinePaymentModel extends OnlinePayment {
  const OnlinePaymentModel({
    required super.id,
    required super.status,
    super.url,
    super.amount,
    super.currency,
    super.orderId,
  });

  /// Throws [ServerException] without a `payment_id`: a payment that can't
  /// be looked up afterwards must not be started.
  factory OnlinePaymentModel.fromJson(dynamic json) {
    final dynamic body = json is Map && json['data'] is Map
        ? json['data']
        : json;
    final String? id = body is Map ? jsonString(body['payment_id']) : null;
    if (body is! Map || id == null) throw const ServerException();
    return OnlinePaymentModel(
      id: id,
      url: _secureUrl(body['payment_url']),
      status: PaymentStatus.fromWire(jsonString(body['status'])),
      amount: jsonDouble(body['amount']),
      currency: jsonString(body['currency']) ?? 'SAR',
      orderId: jsonInt(body['order_id']),
    );
  }

  /// Card details are typed on this page: https or nothing.
  static Uri? _secureUrl(dynamic value) {
    final String? url = jsonHttpUrl(value);
    final Uri? uri = url == null ? null : Uri.parse(url);
    return uri != null && uri.isScheme('https') ? uri : null;
  }
}
