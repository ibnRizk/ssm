import 'package:equatable/equatable.dart';

import '../location/geo_point.dart';

/// One stretch of a delivery the map draws a road route for — e.g. "courier
/// to the store", then "store to the customer".
///
/// A leg's route is fetched once: [id] names the leg, and the origin is
/// taken from the first request for it. A leg that starts at the courier
/// would otherwise be re-routed on every GPS tick.
class RouteLeg extends Equatable {
  /// What the leg is, e.g. `to_pickup` / `delivery` — unique per screen.
  final String stage;

  /// Where the route starts; null while it isn't known yet (e.g. the
  /// courier hasn't reported a position) — no route is fetched until it is.
  final GeoPoint? origin;
  final GeoPoint destination;

  const RouteLeg({required this.stage, required this.destination, this.origin});

  /// The stage and where it ends — a moved destination is a new leg, a
  /// moving origin isn't.
  String get id =>
      '$stage@${destination.latitude.toStringAsFixed(5)},'
      '${destination.longitude.toStringAsFixed(5)}';

  @override
  List<Object?> get props => [stage, origin, destination];
}
