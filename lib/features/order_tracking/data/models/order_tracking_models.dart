import '../../../../core/api/json_readers.dart';
import '../../../../core/delivery_otp/delivery_otp_parser.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/location/geo_point.dart';
import '../../domain/entities/order_status.dart';
import '../../domain/entities/order_tracking.dart';

/// Parsers for the order endpoints. Each throws [ServerException] when the
/// body can't be what the endpoint promises, and reads optional fields
/// leniently — the legacy shapes vary between backend versions.
abstract final class OrderTrackingModels {
  /// `order/track`: `{ id, order_status, order_amount, delivery_charge,
  /// store: { name, phone, latitude, longitude }, delivery_address: {
  /// latitude, longitude } }` — `delivery_address` may come JSON-encoded.
  /// The coordinates are optional: only the map needs them.
  static OrderSummary summaryFromJson(dynamic json) {
    final int? id = json is Map ? jsonInt(json['id']) : null;
    if (json is! Map || id == null) throw const ServerException();
    final dynamic store = json['store'];
    return OrderSummary(
      id: id,
      legacyStatus: jsonString(json['order_status']),
      orderAmount: jsonDouble(json['order_amount']),
      deliveryCharge: jsonDouble(json['delivery_charge']),
      storeName: store is Map ? jsonString(store['name']) : null,
      storePhone: store is Map ? _phone(store['phone']) : null,
      paymentStatus: jsonString(json['payment_status'])?.toLowerCase(),
      paymentMethod: jsonString(json['payment_method'])?.toLowerCase(),
      storeLocation: jsonGeoPoint(store),
      destination: jsonGeoPoint(json['delivery_address']),
    );
  }

  /// The general pharmacy's phone is a "-" placeholder — nothing to call.
  static String? _phone(dynamic value) {
    final String? phone = jsonString(value);
    return phone != null && phone.contains(RegExp(r'\d')) ? phone : null;
  }

  /// `order/details`: a list of `{ quantity, price, item_details }`, where
  /// `item_details` may arrive JSON-encoded as a string. Unusable lines
  /// are skipped. An order without items (a pharmacy request) may answer
  /// the order itself instead: no lines.
  static List<OrderLine> linesFromJson(dynamic json) {
    if (json is Map && jsonInt(json['id']) != null) return const <OrderLine>[];
    if (json is! List) throw const ServerException();
    return json
        .map(_lineFromJson)
        .whereType<OrderLine>()
        .toList(growable: false);
  }

  static OrderLine? _lineFromJson(dynamic json) {
    if (json is! Map) return null;
    final dynamic details = jsonDecodedIfString(json['item_details']);
    final String? name = details is Map ? jsonString(details['name']) : null;
    final int? quantity = jsonInt(json['quantity']);
    final double? price = jsonDouble(json['price']);
    if (name == null || quantity == null || quantity < 1 || price == null) {
      return null;
    }
    return OrderLine(name: name, quantity: quantity, unitPrice: price);
  }

  /// `orders/{id}/tracking`: `{ order_id, ssm_status, tracking_allowed,
  /// driver: { name }, location: { latitude, longitude, is_fresh },
  /// pickup }`. The guide doesn't spell `pickup` out, so it's read as a
  /// point itself or one under `location`.
  static OrderTracking trackingFromJson(dynamic json) {
    final int? orderId = json is Map ? jsonInt(json['order_id']) : null;
    if (json is! Map || orderId == null) throw const ServerException();
    final dynamic driver = json['driver'];
    final dynamic pickup = json['pickup'];
    return OrderTracking(
      orderId: orderId,
      status: statusFromWire(jsonString(json['ssm_status'])),
      trackingAllowed: jsonBool(json['tracking_allowed']) ?? false,
      driverName: driver is Map ? jsonString(driver['name']) : null,
      location: _locationFromJson(json['location']),
      pickup:
          jsonGeoPoint(pickup) ??
          (pickup is Map ? jsonGeoPoint(pickup['location']) : null),
    );
  }

  static DriverLocation? _locationFromJson(dynamic json) {
    if (json is! Map) return null;
    final GeoPoint? point = jsonLatLng(json['latitude'], json['longitude']);
    if (point == null) return null;
    return DriverLocation(
      point: point,
      isFresh: jsonBool(json['is_fresh']) ?? false,
    );
  }

  /// Null for a missing or unknown status — read as pending.
  static OrderStatus? statusFromWire(String? value) => switch (value) {
    'pending_merchant' => OrderStatus.pendingMerchant,
    'accepted' => OrderStatus.accepted,
    'preparing' => OrderStatus.preparing,
    'ready_for_pickup' => OrderStatus.readyForPickup,
    'dispatching' => OrderStatus.dispatching,
    'driver_assigned' => OrderStatus.driverAssigned,
    'driver_accepted' => OrderStatus.driverAccepted,
    'picked_up' => OrderStatus.pickedUp,
    'out_for_delivery' => OrderStatus.outForDelivery,
    'delivered' => OrderStatus.delivered,
    'rejected' => OrderStatus.rejected,
    // A failed or refunded order ended without reaching the customer —
    // shown as cancelled rather than read as pending forever.
    'cancelled' ||
    'canceled' ||
    'failed' ||
    'refunded' => OrderStatus.cancelled,
    'assignment_failed' => OrderStatus.assignmentFailed,
    _ => null,
  };

  /// See [parseDeliveryOtp].
  static DeliveryOtp deliveryOtpFromJson(dynamic json) =>
      parseDeliveryOtp(json);
}
