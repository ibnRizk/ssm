import 'package:dartz/dartz.dart';

import '../error/failures.dart';
import '../location/geo_point.dart';
import 'map_place.dart';

/// Place search, reverse geocoding and road routes, through the backend's
/// Google proxies. Every call can fail — the server key may not be set —
/// so callers treat a [Failure] as "no extra help", never as an error the
/// customer must deal with: the pin and GPS keep working without them.
abstract class MapsRepository {
  /// Places matching [query]; empty when nothing does.
  Future<Either<Failure, List<PlaceSuggestion>>> searchPlaces(String query);

  /// Where a search result is, and its address.
  Future<Either<Failure, ResolvedPlace>> placeDetails(String placeId);

  /// The street address at [point].
  Future<Either<Failure, String>> addressAt(GeoPoint point);

  /// The road route between two points, at least two points long. Routes
  /// are remembered for the session, so asking again is free.
  Future<Either<Failure, List<GeoPoint>>> route(
    GeoPoint origin,
    GeoPoint destination,
  );
}
