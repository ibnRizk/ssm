import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/route_leg.dart';
import 'c2c_parcel_status.dart';

/// The stretch of the trip the map draws a road route for at [status]:
///
/// * driver accepted → the driver to the pickup (sender only — a recipient
///   has no pickup point);
/// * before a driver, at the pickup and on the way → pickup to drop-off,
///   or the driver to the drop-off when the pickup isn't shared;
/// * returning → drop-off back to the pickup.
///
/// Null once the parcel is final, or while the leg's end is unknown. A leg
/// starting at the [driver] takes the driver's position when first asked —
/// later positions don't re-route it (see `RouteCubit`).
RouteLeg? c2cRouteLeg({
  required C2cParcelStatus status,
  GeoPoint? pickup,
  GeoPoint? dropoff,
  GeoPoint? driver,
}) {
  if (status.isTerminal) return null;
  switch (status) {
    case C2cParcelStatus.driverAccepted:
      if (pickup == null) return null;
      return RouteLeg(stage: 'to_pickup', origin: driver, destination: pickup);
    case C2cParcelStatus.returningToSender:
      if (pickup == null) return null;
      return RouteLeg(
        stage: 'return',
        origin: dropoff ?? driver,
        destination: pickup,
      );
    case C2cParcelStatus.draft ||
        C2cParcelStatus.quoted ||
        C2cParcelStatus.pendingPayment ||
        C2cParcelStatus.pendingDispatch ||
        C2cParcelStatus.dispatching ||
        C2cParcelStatus.assignmentFailed ||
        C2cParcelStatus.driverAssigned ||
        C2cParcelStatus.driverAtPickup ||
        C2cParcelStatus.pickedUp ||
        C2cParcelStatus.outForDelivery ||
        C2cParcelStatus.failedDelivery ||
        C2cParcelStatus.unknown ||
        // Terminal ones returned above.
        C2cParcelStatus.delivered ||
        C2cParcelStatus.returnedToSender ||
        C2cParcelStatus.cancelled:
      if (dropoff == null) return null;
      return RouteLeg(
        stage: 'delivery',
        origin: pickup ?? driver,
        destination: dropoff,
      );
  }
}
