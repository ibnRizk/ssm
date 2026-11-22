import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/pharmacy_request_details.dart';

/// Parsers for a sent pharmacy request and the answers to its quote. Read
/// leniently — the shapes aren't fully documented.
abstract final class PharmacyRequestDetailsModel {
  /// `{ "pharmacy_request": {...} }`, `{ "data": {...} }` or a bare object.
  /// Throws [ServerException] without a request id.
  static PharmacyRequestDetails fromJson(dynamic json) {
    final dynamic body = switch (json) {
      {'pharmacy_request': final Map<dynamic, dynamic> r} => r,
      {'data': final Map<dynamic, dynamic> d} => d,
      _ => json,
    };
    final int? id = body is Map ? jsonInt(body['id']) : null;
    if (body is! Map || id == null) throw const ServerException();
    final dynamic store = body['pharmacy_store'] ?? body['store'];
    final int? orderId =
        jsonInt(body['order_id']) ??
        (body['order'] is Map ? jsonInt(body['order']['id']) : null);
    return PharmacyRequestDetails(
      id: id,
      status:
          statusFromWire(jsonString(body['status'])) ??
          (orderId != null
              ? PharmacyRequestStatus.accepted
              : PharmacyRequestStatus.pending),
      statusLabel: jsonLocalizedText(body['status_label']),
      pharmacyName:
          (store is Map ? jsonString(store['name']) : null) ??
          jsonString(body['pharmacy_name']),
      requestText: jsonString(body['request_text']),
      medicineSummary: jsonString(body['medicine_summary']),
      pharmacyNote: jsonString(body['pharmacy_note']),
      rejectionReason:
          jsonString(body['rejection_reason']) ??
          jsonString(body['reject_reason']) ??
          jsonString(body['reason']),
      medicineAmount: jsonDouble(body['medicine_amount']),
      deliveryFee: jsonDouble(body['delivery_fee']),
      totalAmount: jsonDouble(body['total_amount']),
      currency: jsonString(body['currency']) ?? 'SAR',
      hasPrescription: jsonBool(body['has_prescription']) ?? false,
      orderId: orderId,
      createdAt: DateTime.tryParse(
        jsonString(body['created_at']) ?? '',
      )?.toLocal(),
    );
  }

  /// `accept-quote` → `{ order_id, total }` (or the order nested under
  /// `order`). Throws [ServerException] without an order id.
  static PharmacyQuoteAcceptance acceptanceFromJson(dynamic json) {
    if (json is! Map) throw const ServerException();
    final dynamic order = json['order'];
    final int? orderId =
        jsonInt(json['order_id']) ??
        (order is Map ? jsonInt(order['id']) : null);
    if (orderId == null) throw const ServerException();
    return PharmacyQuoteAcceptance(
      orderId: orderId,
      total:
          jsonDouble(json['total']) ??
          jsonDouble(json['total_amount']) ??
          (order is Map ? jsonDouble(order['order_amount']) : null),
    );
  }

  /// Null for an unknown spelling — read as pending (or accepted when an
  /// order is attached), so no answer is offered on a guess.
  static PharmacyRequestStatus? statusFromWire(String? value) => switch (value
      ?.toLowerCase()) {
    'pending' ||
    'submitted' ||
    'new' ||
    'received' ||
    'pending_pharmacy' ||
    'awaiting_pharmacy' => PharmacyRequestStatus.pending,
    'quoted' ||
    'priced' ||
    'quote_sent' ||
    'awaiting_customer' ||
    'pending_customer' ||
    'awaiting_customer_approval' => PharmacyRequestStatus.quoted,
    'accepted' ||
    'quote_accepted' ||
    'approved' ||
    'converted' ||
    'ordered' ||
    'order_created' ||
    'completed' => PharmacyRequestStatus.accepted,
    'rejected' ||
    'pharmacy_rejected' ||
    'rejected_by_pharmacy' => PharmacyRequestStatus.rejected,
    'customer_rejected' ||
    'quote_rejected' ||
    'rejected_by_customer' ||
    'declined' => PharmacyRequestStatus.declined,
    'cancelled' || 'canceled' || 'expired' => PharmacyRequestStatus.cancelled,
    _ => null,
  };
}
