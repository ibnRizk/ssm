import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/store_request.dart';
import '../../domain/entities/store_request_details.dart';

/// Parsers for the `/customer/store-requests` answers. Read leniently —
/// numbers may arrive as strings, and a field the screens can do without
/// is left null rather than failing the response.
abstract final class StoreRequestModels {
  /// The 201 body: `{ "store_request": { "id", ... }, "warning": "..." }`
  /// (or the request under `data`). Throws [ServerException] without the
  /// created request's id.
  static StoreRequestReceipt receiptFromJson(dynamic json) {
    final Map<dynamic, dynamic>? request = _requestOf(json);
    final int? id = request == null ? null : jsonInt(request['id']);
    if (id == null) throw const ServerException();
    return StoreRequestReceipt(
      id: id,
      warning: json is Map ? jsonString(json['warning']) : null,
    );
  }

  /// `{ "store_request": {...} }`, `{ "data": {...} }` or a bare object.
  /// Throws [ServerException] without a request id.
  static StoreRequestDetails detailsFromJson(dynamic json) {
    final Map<dynamic, dynamic>? body = _requestOf(json);
    final StoreRequestDetails? details = body == null ? null : _details(body);
    if (details == null) throw const ServerException();
    return details;
  }

  /// `accept-quote` → `{ order_id, total }` (or the order nested under
  /// `order`). Throws [ServerException] without an order id.
  static StoreQuoteAcceptance acceptanceFromJson(dynamic json) {
    if (json is! Map) throw const ServerException();
    final dynamic order = json['order'];
    final int? orderId =
        jsonInt(json['order_id']) ??
        (order is Map ? jsonInt(order['id']) : null);
    if (orderId == null) throw const ServerException();
    return StoreQuoteAcceptance(
      orderId: orderId,
      total:
          jsonDouble(json['total']) ??
          jsonDouble(json['total_amount']) ??
          (order is Map ? jsonDouble(order['order_amount']) : null),
    );
  }

  static Map<dynamic, dynamic>? _requestOf(dynamic json) => switch (json) {
    {'store_request': final Map<dynamic, dynamic> r} => r,
    {'data': final Map<dynamic, dynamic> d} => d,
    final Map<dynamic, dynamic> bare => bare,
    _ => null,
  };

  static StoreRequestDetails? _details(Map<dynamic, dynamic> body) {
    final int? id = jsonInt(body['id']);
    if (id == null) return null;
    final dynamic store = body['store'];
    final dynamic order = body['order'];
    final int? orderId =
        jsonInt(body['order_id']) ?? (order is Map ? jsonInt(order['id']) : null);
    final dynamic images = body['images'];
    return StoreRequestDetails(
      id: id,
      status:
          statusFromWire(jsonString(body['status'])) ??
          (orderId != null
              ? StoreRequestStatus.accepted
              : StoreRequestStatus.pending),
      statusLabel: jsonLocalizedText(body['status_label']),
      storeId:
          (store is Map ? jsonInt(store['id']) : null) ??
          jsonInt(body['store_id']),
      storeName:
          (store is Map ? jsonString(store['name']) : null) ??
          jsonString(body['store_name']),
      storeLogoUrl: store is Map
          ? jsonHttpUrl(store['logo_full_url'] ?? store['logo'])
          : null,
      requestText: jsonString(body['request_text']),
      imagesCount:
          jsonInt(body['images_count']) ?? (images is List ? images.length : 0),
      quoteSummary: jsonString(body['quote_summary']),
      merchantNote: jsonString(body['merchant_note']),
      rejectionReason:
          jsonString(body['rejection_reason']) ??
          jsonString(body['reject_reason']),
      itemsAmount: jsonDouble(body['items_amount']),
      deliveryFee: jsonDouble(body['delivery_fee']),
      totalAmount: jsonDouble(body['total_amount']),
      currency: jsonString(body['currency']) ?? 'SAR',
      quoteExpiresAt: _date(body['quote_expires_at']),
      deliveryAddress: jsonString(body['delivery_address']),
      orderId: orderId,
      createdAt: _date(body['created_at']),
    );
  }

  static DateTime? _date(dynamic value) =>
      DateTime.tryParse(jsonString(value) ?? '')?.toLocal();

  /// Null for an unknown spelling — read as pending (or accepted when an
  /// order is attached), so no answer is offered on a guess.
  static StoreRequestStatus? statusFromWire(String? value) =>
      switch (value?.trim().toLowerCase()) {
        'pending' || 'submitted' || 'new' => StoreRequestStatus.pending,
        'quoted' || 'priced' => StoreRequestStatus.quoted,
        'accepted' || 'ordered' || 'converted' => StoreRequestStatus.accepted,
        'rejected' || 'store_rejected' => StoreRequestStatus.rejected,
        'declined' ||
        'customer_rejected' ||
        'quote_rejected' => StoreRequestStatus.declined,
        'cancelled' || 'canceled' || 'expired' => StoreRequestStatus.cancelled,
        _ => null,
      };
}
