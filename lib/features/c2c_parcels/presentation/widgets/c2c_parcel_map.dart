import 'package:flutter/material.dart';

import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/widgets/live_route_map.dart';
import '../../../../core/utils/values/strings.dart';

/// Pickup, drop-off, the driver's live position and the current leg's
/// road route — a [LiveRouteMap] with the parcel's labels. The parent
/// should rebuild it only when [driver], an end or [route] changes — see
/// the tracking screen's map selector.
class C2cParcelMap extends StatelessWidget {
  /// Null for a recipient (the server hides it).
  final GeoPoint? pickup;
  final GeoPoint? dropoff;

  /// Null while the viewer may not see the driver.
  final GeoPoint? driver;

  /// The current leg's road route; empty draws the markers alone.
  final List<GeoPoint> route;

  const C2cParcelMap({
    super.key,
    this.pickup,
    this.dropoff,
    this.driver,
    this.route = const <GeoPoint>[],
  });

  @override
  Widget build(BuildContext context) => LiveRouteMap(
    start: pickup,
    end: dropoff,
    courier: driver,
    route: route,
    startLabel: Strings.c2cTrackingPickupMarker,
    endLabel: Strings.c2cTrackingDropoffMarker,
    courierLabel: Strings.c2cTrackingDriver,
  );
}
