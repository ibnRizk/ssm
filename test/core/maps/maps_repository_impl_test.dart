import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/map_place.dart';
import 'package:ssm/core/maps/maps_remote_data_source.dart';
import 'package:ssm/core/maps/maps_repository_impl.dart';

/// Counts calls; [route] answers with [nextRoute] or throws [routeError],
/// optionally held until [gate] completes.
class _FakeRemote implements MapsRemoteDataSource {
  int autocompleteCalls = 0;
  int routeCalls = 0;
  Object? routeError;
  Object? searchError;
  Completer<void>? gate;

  List<GeoPoint> nextRoute = const <GeoPoint>[_a, _b];

  /// The server search's answer; null makes it fail, so search falls back
  /// to [autocomplete].
  List<PlaceSuggestion>? mapSearchResults;
  int mapSearchCalls = 0;

  @override
  Future<List<PlaceSuggestion>> mapSearch(
    String query, {
    String? language,
  }) async {
    mapSearchCalls++;
    return mapSearchResults ?? (throw const ServerException());
  }

  @override
  Future<List<PlaceSuggestion>> autocomplete(String query) async {
    autocompleteCalls++;
    if (searchError case final Object e) throw e;
    return <PlaceSuggestion>[PlaceSuggestion(placeId: 'p', title: query)];
  }

  @override
  Future<ResolvedPlace> placeDetails(String placeId) async =>
      throw const ServerException();

  @override
  Future<String> addressAt(GeoPoint point) async => 'Turbah';

  @override
  Future<List<GeoPoint>> route(GeoPoint origin, GeoPoint destination) async {
    routeCalls++;
    await gate?.future;
    if (routeError case final Object e) throw e;
    return nextRoute;
  }
}

const GeoPoint _a = GeoPoint(latitude: 21.2146, longitude: 41.633);
const GeoPoint _b = GeoPoint(latitude: 21.22, longitude: 41.64);
const GeoPoint _c = GeoPoint(latitude: 21.30, longitude: 41.70);

void main() {
  late _FakeRemote remote;
  late MapsRepositoryImpl repository;

  setUp(() {
    remote = _FakeRemote();
    repository = MapsRepositoryImpl(remote: remote, routeCacheSize: 2);
  });

  group('searchPlaces', () {
    test('trims the text before sending it', () async {
      final Either<Failure, List<PlaceSuggestion>> result = await repository
          .searchPlaces('  mall  ');
      expect(result.getOrElse(() => <PlaceSuggestion>[]).single.title, 'mall');
    });

    test('blank text answers empty without a request', () async {
      final Either<Failure, List<PlaceSuggestion>> result = await repository
          .searchPlaces('   ');
      expect(result.getOrElse(() => <PlaceSuggestion>[_x]), isEmpty);
      expect(remote.autocompleteCalls, 0);
    });

    test('an exception comes back as a failure, not a throw', () async {
      remote.searchError = const ServerException();
      expect(
        await repository.searchPlaces('mall'),
        isA<Left<Failure, dynamic>>(),
      );
    });

    test('when map-search succeeds, autocomplete is not called', () async {
      remote.mapSearchResults = const <PlaceSuggestion>[_x];

      await repository.searchPlaces('turbah');

      expect(remote.mapSearchCalls, 1);
      expect(remote.autocompleteCalls, 0);
    });

    test('when map-search fails, autocomplete is used as fallback', () async {
      // mapSearchResults is null by default → mapSearch throws → fallback
      await repository.searchPlaces('turbah');

      expect(remote.mapSearchCalls, 1);
      expect(remote.autocompleteCalls, 1);
    });

    test('when both map-search and autocomplete fail, returns Left', () async {
      remote.searchError = const ServerException();

      final Either<Failure, List<PlaceSuggestion>> result =
          await repository.searchPlaces('turbah');

      expect(result, isA<Left<Failure, dynamic>>());
      expect(remote.mapSearchCalls, 1);
      expect(remote.autocompleteCalls, 1);
    });
  });

  group('route', () {
    test('a route asked for again is answered from the cache', () async {
      await repository.route(_a, _b);
      final Either<Failure, List<GeoPoint>> again = await repository.route(
        _a,
        _b,
      );

      expect(remote.routeCalls, 1);
      expect(again, isA<Right<Failure, List<GeoPoint>>>());
    });

    test('GPS jitter under ~11 m reuses the cached route', () async {
      await repository.route(_a, _b);
      await repository.route(
        const GeoPoint(latitude: 21.21462, longitude: 41.63302),
        _b,
      );

      expect(remote.routeCalls, 1);
    });

    test('two asks at once share one request', () async {
      remote.gate = Completer<void>();
      final Future<Either<Failure, List<GeoPoint>>> first = repository.route(
        _a,
        _b,
      );
      final Future<Either<Failure, List<GeoPoint>>> second = repository.route(
        _a,
        _b,
      );
      remote.gate!.complete();
      await Future.wait(<Future<Object?>>[first, second]);

      expect(remote.routeCalls, 1);
    });

    test('a failure is not cached — the server key may be set later', () async {
      remote.routeError = const ServerException();
      expect(await repository.route(_a, _b), isA<Left<Failure, dynamic>>());

      remote.routeError = null;
      expect(await repository.route(_a, _b), isA<Right<Failure, dynamic>>());
      expect(remote.routeCalls, 2);
    });

    test('a network error is a NetworkFailure', () async {
      remote.routeError = const InternetConnectionException();
      expect(
        await repository.route(_a, _b),
        const Left<Failure, List<GeoPoint>>(NetworkFailure()),
      );
    });

    test('drops the least recently used route beyond the cache size', () async {
      await repository.route(_a, _b); // 1
      await repository.route(_a, _c); // 2
      await repository.route(_a, _b); // cached; now the most recent
      await repository.route(_b, _c); // 3 — evicts _a→_c
      expect(remote.routeCalls, 3);

      await repository.route(_a, _b); // still cached
      expect(remote.routeCalls, 3);
      await repository.route(_a, _c); // evicted — fetched again
      expect(remote.routeCalls, 4);
    });
  });
}

const PlaceSuggestion _x = PlaceSuggestion(placeId: 'x', title: 'x');
