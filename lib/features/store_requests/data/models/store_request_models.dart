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

  /// `GET /customer/store-requests`: `{ total_size, limit, offset,
  /// store_requests: [...] }` (or the rows under `data`, or a bare list).
  /// Each row reads like the details; a row without an id is skipped.
  /// Throws [ServerException] without a list.
  static StoreRequestsPage pageFromJson(dynamic json) {
    final List<dynamic>? rows = switch (json) {
      {'store_requests': final List<dynamic> list} => list,
      {'data': final List<dynamic> list} => list,
      final List<dynamic> list => list,
      _ => null,
    };
    if (rows == null) throw const ServerException();
    final List<StoreRequestDetails> requests = rows
        .map((dynamic row) => row is Map ? _details(row) : null)
        .whereType<StoreRequestDetails>()
        .toList(growable: false);
    return StoreRequestsPage(
      requests: requests,
      totalSize:
          (json is Map
              ? jsonInt(json['total_size']) ?? jsonInt(json['total'])
              : null) ??
          requests.length,
    );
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
        jsonInt(body['order_id']) ??
        (order is Map ? jsonInt(order['id']) : null);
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
      imageIndexes: imageIndexesFromJson(images),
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
      createdAt: _date(body['created_at'] ?? body['submitted_at']),
    );
  }

  /// The `{index}` of each entry of the details' `images` — a private URL
  /// ending in `/images/{index}`, as a string or under `url` / `full_url` /
  /// `image_url`, or an explicit `index`. Only the index is kept: the app
  /// rebuilds the path itself, so the bearer token never goes to a URL
  /// from the response. Empty unless every entry gives one, so a partial
  /// read never hides a photo.
  static List<int> imageIndexesFromJson(dynamic images) {
    if (images is! List || images.isEmpty) return const <int>[];
    final List<int> indexes = <int>[];
    for (final dynamic image in images) {
      final int? index = _imageIndex(image);
      if (index == null) return const <int>[];
      indexes.add(index);
    }
    return List<int>.unmodifiable(indexes);
  }

  static final RegExp _imagePathIndex = RegExp(r'/images/(\d+)/?$');

  static int? _imageIndex(dynamic image) {
    if (image is Map) {
      final int? index = jsonInt(image['index']);
      if (index != null && index >= 0) return index;
    }
    final String? url = image is Map
        ? jsonString(image['url'] ?? image['full_url'] ?? image['image_url'])
        : jsonString(image);
    final String? path = url == null ? null : Uri.tryParse(url)?.path;
    final String? digits = path == null
        ? null
        : _imagePathIndex.firstMatch(path)?.group(1);
    return digits == null ? null : int.tryParse(digits);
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
