import 'dart:collection';

import 'package:dartz/dartz.dart';

import '../api/safe_api_call.dart';
import '../error/failures.dart';
import '../location/geo_point.dart';
import 'map_place.dart';
import 'maps_remote_data_source.dart';
import 'maps_repository.dart';

class MapsRepositoryImpl implements MapsRepository {
  final MapsRemoteDataSource remote;

  /// How many routes are remembered; the oldest is dropped first.
  final int routeCacheSize;

  MapsRepositoryImpl({required this.remote, this.routeCacheSize = 16});

  /// Insertion-ordered, so the first key is the least recently used.
  final LinkedHashMap<String, List<GeoPoint>> _routes =
      LinkedHashMap<String, List<GeoPoint>>();

  /// Two maps asking for the same route at once share one request.
  final Map<String, Future<Either<Failure, List<GeoPoint>>>> _inFlight =
      <String, Future<Either<Failure, List<GeoPoint>>>>{};

  @override
  Future<Either<Failure, List<PlaceSuggestion>>> searchPlaces(String query) {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return Future.value(const Right(<PlaceSuggestion>[]));
    }
    return _searchPlaces(trimmed);
  }

  /// The free server search first; Google's autocomplete only when it
  /// fails — it needs the server key, so it may well fail too.
  Future<Either<Failure, List<PlaceSuggestion>>> _searchPlaces(
    String query,
  ) async {
    final Either<Failure, List<PlaceSuggestion>> own = await safeApiCall(
      () => remote.mapSearch(query),
    );
    if (own.isRight()) return own;
    return safeApiCall(() => remote.autocomplete(query));
  }

  @override
  Future<Either<Failure, ResolvedPlace>> placeDetails(String placeId) =>
      safeApiCall(() => remote.placeDetails(placeId));

  @override
  Future<Either<Failure, String>> addressAt(GeoPoint point) =>
      safeApiCall(() => remote.addressAt(point));

  @override
  Future<Either<Failure, List<GeoPoint>>> route(
    GeoPoint origin,
    GeoPoint destination,
  ) {
    final String key = '${_cell(origin)}>${_cell(destination)}';
    final List<GeoPoint>? cached = _routes.remove(key);
    if (cached != null) {
      _routes[key] = cached; // Now the most recently used.
      return Future.value(Right(cached));
    }
    // A block body: `=> _inFlight.remove(key)` would hand whenComplete the
    // removed future — this very one — to wait for, which never completes.
    return _inFlight[key] ??= _fetchRoute(key, origin, destination)
        .whenComplete(() {
          _inFlight.remove(key);
        });
  }

  Future<Either<Failure, List<GeoPoint>>> _fetchRoute(
    String key,
    GeoPoint origin,
    GeoPoint destination,
  ) async {
    final Either<Failure, List<GeoPoint>> result = await safeApiCall(
      () => remote.route(origin, destination),
    );
    // Failures aren't remembered: the server key may be set any time.
    result.fold((_) {}, (List<GeoPoint> path) {
      _routes[key] = List<GeoPoint>.unmodifiable(path);
      while (_routes.length > routeCacheSize) {
        _routes.remove(_routes.keys.first);
      }
    });
    return result;
  }

  /// ~11 m: GPS jitter between two asks for the same trip is one route.
  static String _cell(GeoPoint p) =>
      '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';
}
