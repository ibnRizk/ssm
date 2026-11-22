import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/map_place.dart';
import 'package:ssm/core/maps/maps_repository.dart';

/// Each call is recorded and waits for the test to answer it, so the order
/// answers arrive in — stale ones included — is up to the test.
class FakeMapsRepository implements MapsRepository {
  final List<String> searches = <String>[];
  final List<Completer<Either<Failure, List<PlaceSuggestion>>>> searchCalls =
      <Completer<Either<Failure, List<PlaceSuggestion>>>>[];

  final List<String> detailsRequests = <String>[];
  final List<Completer<Either<Failure, ResolvedPlace>>> detailsCalls =
      <Completer<Either<Failure, ResolvedPlace>>>[];

  final List<GeoPoint> geocodes = <GeoPoint>[];
  final List<Completer<Either<Failure, String>>> geocodeCalls =
      <Completer<Either<Failure, String>>>[];

  final List<(GeoPoint, GeoPoint)> routes = <(GeoPoint, GeoPoint)>[];
  final List<Completer<Either<Failure, List<GeoPoint>>>> routeCalls =
      <Completer<Either<Failure, List<GeoPoint>>>>[];

  @override
  Future<Either<Failure, List<PlaceSuggestion>>> searchPlaces(String query) {
    searches.add(query);
    final Completer<Either<Failure, List<PlaceSuggestion>>> call =
        Completer<Either<Failure, List<PlaceSuggestion>>>();
    searchCalls.add(call);
    return call.future;
  }

  @override
  Future<Either<Failure, ResolvedPlace>> placeDetails(String placeId) {
    detailsRequests.add(placeId);
    final Completer<Either<Failure, ResolvedPlace>> call =
        Completer<Either<Failure, ResolvedPlace>>();
    detailsCalls.add(call);
    return call.future;
  }

  @override
  Future<Either<Failure, String>> addressAt(GeoPoint point) {
    geocodes.add(point);
    final Completer<Either<Failure, String>> call =
        Completer<Either<Failure, String>>();
    geocodeCalls.add(call);
    return call.future;
  }

  @override
  Future<Either<Failure, List<GeoPoint>>> route(
    GeoPoint origin,
    GeoPoint destination,
  ) {
    routes.add((origin, destination));
    final Completer<Either<Failure, List<GeoPoint>>> call =
        Completer<Either<Failure, List<GeoPoint>>>();
    routeCalls.add(call);
    return call.future;
  }
}
