import 'package:equatable/equatable.dart';

import 'geo_point.dart';

/// What the catalog is scoped to right now — the outcome of resolving the
/// delivery zone. The live location by default; a spot the customer picked
/// on the map when they'd rather (or the GPS can't be read). Saved
/// addresses are gone: nothing here comes from the server.
sealed class ActiveDeliveryLocation extends Equatable {
  const ActiveDeliveryLocation();

  @override
  List<Object?> get props => [];
}

/// The zone at the device's live location.
final class LiveDeliveryLocation extends ActiveDeliveryLocation {
  const LiveDeliveryLocation();
}

/// A spot the customer picked on the map, kept on the device only.
final class PinnedDeliveryLocation extends ActiveDeliveryLocation {
  final GeoPoint point;

  /// The spot's name, when the map knew it.
  final String? label;

  const PinnedDeliveryLocation(this.point, {this.label});

  @override
  List<Object?> get props => [point, label];
}
