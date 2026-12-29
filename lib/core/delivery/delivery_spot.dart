import 'package:equatable/equatable.dart';

import '../location/geo_point.dart';

/// A place to deliver to, with its address in words. On its own it isn't
/// tied to a store — e.g. a pharmacy request, which goes to the nearest
/// courier. `DeliveryPoint` is one the server checked for a store.
class DeliverySpot extends Equatable {
  /// The server's name for the spot, e.g. "السلام, تربة".
  final String address;
  final GeoPoint location;

  /// The signed-in customer's name and phone, when the server filled them.
  final String? contactPersonName;
  final String? contactPersonNumber;

  const DeliverySpot({
    required this.address,
    required this.location,
    this.contactPersonName,
    this.contactPersonNumber,
  });

  @override
  List<Object?> get props => [
    address,
    location,
    contactPersonName,
    contactPersonNumber,
  ];
}
