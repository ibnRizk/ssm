import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/route_leg.dart';
import 'order_status.dart';

/// Whether [status] has a courier on the road — the stages the tracking
/// map is shown for.
bool orderHasCourierOnTheWay(OrderStatus status) =>
    status == OrderStatus.driverAccepted ||
    status == OrderStatus.pickedUp ||
    status == OrderStatus.outForDelivery;

/// The stretch of the delivery the map draws a road route for at [status]:
/// the courier to the store until pickup, then the store (or, without its
/// location, the courier) to the customer. Null in any other stage, or
/// while that stretch's end is unknown.
///
/// A leg starting at the [courier] takes the courier's position when first
/// asked — later positions don't re-route it (see `RouteCubit`).
RouteLeg? orderRouteLeg({
  required OrderStatus status,
  GeoPoint? store,
  GeoPoint? destination,
  GeoPoint? courier,
}) => switch (status) {
  OrderStatus.driverAccepted when store != null => RouteLeg(
    stage: 'to_store',
    origin: courier,
    destination: store,
  ),
  OrderStatus.pickedUp ||
  OrderStatus.outForDelivery when destination != null => RouteLeg(
    stage: 'delivery',
    origin: store ?? courier,
    destination: destination,
  ),
  _ => null,
};
