import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/route_cubit.dart';
import '../../../../core/maps/widgets/live_route_map.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/order_tracking_cubit.dart';
import '../cubit/order_tracking_state.dart';

/// The store, the customer's address, the courier and the current leg's
/// road route, while a courier is on the way. Expects an
/// [OrderTrackingCubit] and a [RouteCubit] above it; rebuilds only when
/// one of its points or the route changes.
class OrderTrackingMap extends StatelessWidget {
  const OrderTrackingMap({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      OrderTrackingCubit,
      OrderTrackingState,
      (GeoPoint?, GeoPoint?, GeoPoint?)
    >(
      selector: (OrderTrackingState state) => state is OrderTrackingLoaded
          ? (state.mapStore, state.mapDestination, state.courierPoint)
          : (null, null, null),
      builder:
          (BuildContext context, (GeoPoint?, GeoPoint?, GeoPoint?) points) {
            final (GeoPoint? store, GeoPoint? destination, GeoPoint? courier) =
                points;
            return BlocSelector<RouteCubit, RouteState, List<GeoPoint>>(
              selector: (RouteState state) => state.path,
              builder: (BuildContext context, List<GeoPoint> route) =>
                  LiveRouteMap(
                    start: store,
                    end: destination,
                    courier: courier,
                    route: route,
                    startLabel: Strings.orderTrackingStoreLabel,
                    endLabel: Strings.orderTrackingMapDestination,
                    courierLabel: Strings.orderTrackingCourierLabel,
                  ),
            );
          },
    );
  }
}
