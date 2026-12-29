import 'delivery_spot.dart';

export 'delivery_spot.dart';

/// `errors[0].code` when a delivery pin is outside the store's zone.
const String deliveryOutOfZoneCode = 'coordinates';

/// Where the customer's GPS fix or map pin came from.
enum DeliveryPointSource { currentLocation, mapPin }

/// A one-time delivery pin, checked by the server for one store: covered by
/// the store's zone, named, and priced by road distance. Never saved —
/// every order or request carries its own (saved addresses were removed).
class DeliveryPoint extends DeliverySpot {
  final int storeId;

  /// The zone the pin is in — the order is scoped to it.
  final int? zoneId;

  /// Store to pin. Road distance unless routing was down
  /// ([isStraightLine]) — the quote and the order must both use it.
  final double distanceKm;
  final bool isStraightLine;

  /// Before coupons, subscription and loyalty — `order/quote` applies those.
  final double deliveryCharge;
  final String currency;

  const DeliveryPoint({
    required this.storeId,
    required super.address,
    required super.location,
    required this.distanceKm,
    required this.deliveryCharge,
    this.zoneId,
    this.isStraightLine = false,
    this.currency = 'SAR',
    super.contactPersonName,
    super.contactPersonNumber,
  });

  @override
  List<Object?> get props => [
    storeId,
    zoneId,
    address,
    location,
    distanceKm,
    isStraightLine,
    deliveryCharge,
    currency,
    contactPersonName,
    contactPersonNumber,
  ];
}
