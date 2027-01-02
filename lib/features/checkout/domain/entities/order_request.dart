import 'package:equatable/equatable.dart';

import '../../../../core/location/geo_point.dart';

/// Why an order can't be placed yet — checked before anything is sent.
enum CheckoutIssue {
  emptyCart,

  /// The cart lines don't say which store they're from.
  unknownStore,

  /// No delivery location yet — the GPS fix or map pin is still missing.
  noDeliveryLocation,

  /// The cart is below the store's minimum order.
  belowMinimumOrder,

  /// Some cart items are no longer available.
  unavailableItems,
}

enum OrderPaymentMethod {
  cashOnDelivery,

  /// Through Moyasar, right after placing: the store gets the order only
  /// once it's paid.
  online,
}

/// An order for the customer's cart, delivered to a one-time location. The
/// server builds the order from the cart and
/// recomputes prices, tax and the delivery fee, so [orderAmount] only
/// satisfies validation.
class OrderRequest extends Equatable {
  final int storeId;
  final double orderAmount;

  /// Store to delivery location, as quoted — the delivery fee depends on it.
  final double distanceKm;
  final String deliveryAddress;
  final GeoPoint location;

  /// Null to let the server use the signed-in customer's own.
  final String? contactPersonName;
  final String? contactPersonNumber;

  /// The delivery location's zone; the order is scoped to it when known.
  final int? zoneId;
  final OrderPaymentMethod paymentMethod;

  const OrderRequest({
    required this.storeId,
    required this.orderAmount,
    required this.distanceKm,
    required this.deliveryAddress,
    required this.location,
    this.contactPersonName,
    this.contactPersonNumber,
    this.zoneId,
    this.paymentMethod = OrderPaymentMethod.cashOnDelivery,
  });

  @override
  List<Object?> get props => [
    storeId,
    orderAmount,
    distanceKm,
    deliveryAddress,
    location,
    contactPersonName,
    contactPersonNumber,
    zoneId,
    paymentMethod,
  ];
}

/// The server's answer to a placed order.
class PlacedOrder extends Equatable {
  final int id;

  /// The server-computed total, delivery included. Null when not sent.
  final double? totalAmount;

  const PlacedOrder({required this.id, this.totalAmount});

  @override
  List<Object?> get props => [id, totalAmount];
}
