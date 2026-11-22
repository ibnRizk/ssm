import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../error/failures.dart';
import '../location/geo_point.dart';
import 'maps_repository.dart';
import 'route_leg.dart';

enum RouteStatus {
  /// No leg to draw (or its start isn't known yet).
  idle,
  loading,

  /// [RouteState.path] holds the road route.
  ready,

  /// The route couldn't be had — the map shows its markers alone.
  unavailable,
}

class RouteState extends Equatable {
  final RouteStatus status;

  /// The [RouteLeg.id] the state is about; null when idle.
  final String? legId;

  /// Empty unless [status] is [RouteStatus.ready].
  final List<GeoPoint> path;

  const RouteState({
    this.status = RouteStatus.idle,
    this.legId,
    this.path = const <GeoPoint>[],
  });

  @override
  List<Object?> get props => [status, legId, path];
}

/// Screen-scoped, beside a live tracking map: the road route of the
/// delivery's current leg, fetched once per leg. A courier's position
/// streams in every few seconds; re-routing on each one would hit
/// `direction-api` constantly for a line that barely changes.
///
/// A failed route is not retried for the same leg — markers alone are a
/// fine map, and the server key may simply not be set.
class RouteCubit extends Cubit<RouteState> {
  final MapsRepository repository;

  RouteCubit({required this.repository}) : super(const RouteState());

  /// Follows [leg]: fetches its route if it's a new leg with a known
  /// start, and does nothing for the leg already shown. Null (no leg, e.g.
  /// the delivery ended) clears the route.
  Future<void> follow(RouteLeg? leg) async {
    if (leg == null) {
      if (state.status != RouteStatus.idle) emit(const RouteState());
      return;
    }
    final String id = leg.id;
    if (state.legId == id) return;
    final GeoPoint? origin = leg.origin;
    if (origin == null) {
      // A previous leg's line would mislead; wait for this one's start.
      if (state.status != RouteStatus.idle) emit(const RouteState());
      return;
    }
    emit(RouteState(status: RouteStatus.loading, legId: id));
    final Either<Failure, List<GeoPoint>> result = await repository.route(
      origin,
      leg.destination,
    );
    // The delivery moved to another leg meanwhile.
    if (isClosed || state.legId != id) return;
    emit(
      result.fold(
        (_) => RouteState(status: RouteStatus.unavailable, legId: id),
        (List<GeoPoint> path) =>
            RouteState(status: RouteStatus.ready, legId: id, path: path),
      ),
    );
  }
}
