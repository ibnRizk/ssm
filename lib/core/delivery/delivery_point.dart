import 'package:equatable/equatable.dart';

import '../location/geo_point.dart';

/// `errors[0].code` when a delivery pin is outside the store's zone.
const String deliveryOutOfZoneCode = 'coordinates';

/// Where the customer's GPS fix or map pin came from.
enum DeliveryPointSource { currentLocation, mapPin }

/// A one-time delivery pin, checked by the server for one store: covered by
/// the store's zone, named, and priced by road distance. Never saved —
/// every order or request carries its own (saved addresses were removed).
class DeliveryPoint extends Equatable {
  final int storeId;

  /// The zone the pin is in — the order is scoped to it.
  final int? zoneId;

  /// The server's name for the spot, e.g. "السلام, تربة".
  final String address;
  final GeoPoint location;

  /// Store to pin. Road distance unless routing was down
  /// ([isStraightLine]) — the quote and the order must both use it.
  final double distanceKm;
  final bool isStraightLine;

  /// Before coupons, subscription and loyalty — `order/quote` applies those.
  final double deliveryCharge;
  final String currency;

  /// The signed-in customer's name and phone, as the server filled them.
  final String? contactPersonName;
  final String? contactPersonNumber;

  const DeliveryPoint({
    required this.storeId,
    required this.address,
    required this.location,
    required this.distanceKm,
    required this.deliveryCharge,
    this.zoneId,
    this.isStraightLine = false,
    this.currency = 'SAR',
    this.contactPersonName,
    this.contactPersonNumber,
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
