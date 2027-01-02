import 'package:equatable/equatable.dart';

import '../../../../core/location/geo_point.dart';
import '../../../../core/payments/order_payment.dart';
import 'order_status.dart';

export '../../../../core/delivery_otp/delivery_otp.dart' show DeliveryOtp;

/// `GET /customer/order/track` — the legacy summary.
class OrderSummary extends Equatable {
  final int id;

  /// The legacy `order_status` — see [OrderStatus.resolve].
  final String? legacyStatus;
  final double? orderAmount;
  final double? deliveryCharge;
  final String? storeName;
  final String? storePhone;

  /// `payment_status` (`paid` / `unpaid`) and `payment_method`
  /// (`cash_on_delivery`, …), lowercased.
  final String? paymentStatus;
  final String? paymentMethod;

  /// Where the order is picked up and delivered — for the tracking map.
  /// Null when the payload doesn't carry them.
  final GeoPoint? storeLocation;
  final GeoPoint? destination;

  const OrderSummary({
    required this.id,
    this.legacyStatus,
    this.orderAmount,
    this.deliveryCharge,
    this.storeName,
    this.storePhone,
    this.paymentStatus,
    this.paymentMethod,
    this.storeLocation,
    this.destination,
  });

  bool get isPaid => paymentStatus == OrderPaymentWire.paid;

  bool get isPaidOnline => isPaid && paymentMethod == OrderPaymentWire.online;

  /// See [OrderPaymentWire.awaitsOnlinePayment].
  bool get awaitsOnlinePayment => OrderPaymentWire.awaitsOnlinePayment(
    method: paymentMethod,
    status: paymentStatus,
  );

  /// Cash on delivery — or unknown, read as the same.
  bool get isCash => paymentMethod == null || paymentMethod!.contains('cash');

  @override
  List<Object?> get props => [
    id,
    legacyStatus,
    orderAmount,
    deliveryCharge,
    storeName,
    storePhone,
    paymentStatus,
    paymentMethod,
    storeLocation,
    destination,
  ];
}

/// One line of `GET /customer/order/details`.
class OrderLine extends Equatable {
  final String name;
  final int quantity;
  final double unitPrice;

  const OrderLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  double get lineTotal => unitPrice * quantity;

  @override
  List<Object?> get props => [name, quantity, unitPrice];
}

/// The driver's last reported position.
class DriverLocation extends Equatable {
  final GeoPoint point;

  /// False when the last position is older than the backend's freshness
  /// window — show "location unavailable" then.
  final bool isFresh;

  const DriverLocation({required this.point, required this.isFresh});

  @override
  List<Object?> get props => [point, isFresh];
}

/// `GET /customer/orders/{id}/tracking` — the SSM shape.
class OrderTracking extends Equatable {
  final int orderId;

  /// `ssm_status`; null until the merchant first acts on the order.
  final OrderStatus? status;
  final bool trackingAllowed;

  /// Only while a driver is on the order. No phone is shared.
  final String? driverName;
  final DriverLocation? location;

  /// Where the courier collects the order (the store), when sent.
  final GeoPoint? pickup;

  const OrderTracking({
    required this.orderId,
    this.status,
    this.trackingAllowed = false,
    this.driverName,
    this.location,
    this.pickup,
  });

  @override
  List<Object?> get props => [
    orderId,
    status,
    trackingAllowed,
    driverName,
    location,
    pickup,
  ];
}
