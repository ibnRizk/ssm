import '../api/api_endpoints.dart';
import '../api/dio_consumer.dart';
import '../api/json_readers.dart';
import '../error/exceptions.dart';
import '../location/geo_point.dart';
import 'map_place.dart';
import 'polyline_codec.dart';

/// The backend's Google proxies. Each throws [ServerException] when the
/// body holds nothing usable — Google refusing (no server key yet) arrives
/// as an `error` / `status` body with HTTP 200, so it lands here too.
abstract class MapsRemoteDataSource {
  /// The server's own search; every result carries its point. Empty when
  /// nothing matches — not an error.
  Future<List<PlaceSuggestion>> mapSearch(String query, {String? language});

  /// Empty when nothing matches — not an error.
  Future<List<PlaceSuggestion>> autocomplete(String query);

  Future<ResolvedPlace> placeDetails(String placeId);

  /// The street address at [point].
  Future<String> addressAt(GeoPoint point);

  /// The road route, as a polyline of at least two points.
  Future<List<GeoPoint>> route(GeoPoint origin, GeoPoint destination);
}

class MapsRemoteDataSourceImpl implements MapsRemoteDataSource {
  final DioConsumer consumer;

  const MapsRemoteDataSourceImpl({required this.consumer});

  @override
  Future<List<PlaceSuggestion>> mapSearch(
    String query, {
    String? language,
  }) async => MapsModels.mapSearchFromJson(
    await consumer.get(
      ApiEndpoints.mapSearch,
      queryParameters: <String, dynamic>{
        'search_text': query,
        if (language != null) 'language': language,
      },
    ),
  );

  @override
  Future<List<PlaceSuggestion>> autocomplete(String query) async =>
      MapsModels.suggestionsFromJson(
        await consumer.get(
          ApiEndpoints.placeAutocomplete,
          queryParameters: <String, dynamic>{'search_text': query},
        ),
      );

  @override
  Future<ResolvedPlace> placeDetails(String placeId) async =>
      MapsModels.placeFromJson(
        await consumer.get(
          ApiEndpoints.placeDetails,
          queryParameters: <String, dynamic>{'placeid': placeId},
        ),
      );

  @override
  Future<String> addressAt(GeoPoint point) async => MapsModels.addressFromJson(
    await consumer.get(
      ApiEndpoints.geocode,
      queryParameters: <String, dynamic>{
        'lat': point.latitude,
        'lng': point.longitude,
      },
    ),
  );

  @override
  Future<List<GeoPoint>> route(GeoPoint origin, GeoPoint destination) async =>
      MapsModels.routeFromJson(
        await consumer.get(
          ApiEndpoints.directions,
          queryParameters: <String, dynamic>{
            'origin_lat': origin.latitude,
            'origin_lng': origin.longitude,
            'destination_lat': destination.latitude,
            'destination_lng': destination.longitude,
          },
        ),
      );
}

/// Parsers for Google's bodies as the backend passes them through. Both
/// generations are read — Places (New) / Routes and the legacy Places /
/// Directions — since which one the server calls is its choice.
abstract final class MapsModels {
  /// `/config/map-search`: `{ data: [ { place_id, title, address,
  /// full_text, latitude, longitude } ] }`. Rows without an id, a name or
  /// a point are skipped. Throws when there's no `data` list.
  static List<PlaceSuggestion> mapSearchFromJson(dynamic json) {
    final dynamic data = json is Map ? json['data'] : null;
    if (data is! List) throw const ServerException();
    return <PlaceSuggestion>[
      for (final dynamic row in data)
        if (row is Map)
          if ((
                jsonString(row['place_id']),
                jsonString(row['title']) ?? jsonString(row['full_text']),
                jsonLatLng(row['latitude'], row['longitude']),
              )
              case (final String id, final String title, final GeoPoint point))
            PlaceSuggestion(
              placeId: id,
              title: title,
              subtitle: jsonString(row['address']),
              point: point,
            ),
    ];
  }

  /// `{ suggestions: [ { placePrediction: { placeId, text: { text },
  /// structuredFormat: { mainText: { text }, secondaryText: { text } } } } ] }`
  /// or legacy `{ predictions: [ { place_id, description,
  /// structured_formatting: { main_text, secondary_text } } ], status }`.
  /// Rows without an id or a name are skipped.
  static List<PlaceSuggestion> suggestionsFromJson(dynamic json) {
    _throwIfRefused(json);
    final Map<dynamic, dynamic> body = json as Map<dynamic, dynamic>;
    final dynamic suggestions = body['suggestions'];
    final dynamic predictions = body['predictions'];
    if (suggestions is List) {
      return suggestions
          .map(_suggestionFromNew)
          .whereType<PlaceSuggestion>()
          .toList(growable: false);
    }
    if (predictions is List) {
      return predictions
          .map(_suggestionFromLegacy)
          .whereType<PlaceSuggestion>()
          .toList(growable: false);
    }
    // Places (New) omits `suggestions` altogether when nothing matches.
    if (body.isEmpty || _status(body) == 'ZERO_RESULTS') {
      return const <PlaceSuggestion>[];
    }
    throw const ServerException();
  }

  static PlaceSuggestion? _suggestionFromNew(dynamic row) {
    final dynamic prediction = row is Map ? row['placePrediction'] : null;
    if (prediction is! Map) return null;
    final String? id = jsonString(prediction['placeId']);
    final dynamic format = prediction['structuredFormat'];
    final String? main = format is Map ? _text(format['mainText']) : null;
    final String? secondary = format is Map
        ? _text(format['secondaryText'])
        : null;
    final String? full = _text(prediction['text']);
    final String? title = main ?? full;
    if (id == null || title == null) return null;
    return PlaceSuggestion(
      placeId: id,
      title: title,
      subtitle: main != null ? secondary : null,
    );
  }

  static PlaceSuggestion? _suggestionFromLegacy(dynamic row) {
    if (row is! Map) return null;
    final String? id = jsonString(row['place_id']);
    final dynamic format = row['structured_formatting'];
    final String? main = format is Map ? jsonString(format['main_text']) : null;
    final String? secondary = format is Map
        ? jsonString(format['secondary_text'])
        : null;
    final String? title = main ?? jsonString(row['description']);
    if (id == null || title == null) return null;
    return PlaceSuggestion(
      placeId: id,
      title: title,
      subtitle: main != null ? secondary : null,
    );
  }

  /// `{ location: { latitude, longitude }, formattedAddress, displayName:
  /// { text } }` or legacy `{ result: { geometry: { location: { lat, lng }
  /// }, formatted_address }, status }`. Throws without a location.
  static ResolvedPlace placeFromJson(dynamic json) {
    _throwIfRefused(json);
    final Map<dynamic, dynamic> body = json as Map<dynamic, dynamic>;
    final dynamic legacy = body['result'];
    if (legacy is Map) {
      final dynamic geometry = legacy['geometry'];
      final GeoPoint? point = geometry is Map
          ? jsonGeoPoint(geometry['location'])
          : null;
      if (point == null) throw const ServerException();
      return ResolvedPlace(
        point: point,
        address:
            jsonString(legacy['formatted_address']) ??
            jsonString(legacy['name']),
      );
    }
    final GeoPoint? point = jsonGeoPoint(body['location']);
    if (point == null) throw const ServerException();
    return ResolvedPlace(
      point: point,
      address:
          jsonString(body['formattedAddress']) ?? _text(body['displayName']),
    );
  }

  /// The first `results[].formatted_address` (or `formattedAddress`).
  /// Throws when there's none — `ZERO_RESULTS` included: an empty address
  /// is no use to the customer either.
  static String addressFromJson(dynamic json) {
    _throwIfRefused(json);
    final dynamic results = (json as Map<dynamic, dynamic>)['results'];
    if (results is List) {
      for (final dynamic result in results) {
        if (result is! Map) continue;
        final String? address =
            jsonString(result['formatted_address']) ??
            jsonString(result['formattedAddress']);
        if (address != null) return address;
      }
    }
    throw const ServerException();
  }

  /// The first route's line: Routes `polyline.encodedPolyline` (or
  /// `polyline.geoJsonLinestring.coordinates`, `[lng, lat]` pairs), or
  /// legacy `overview_polyline.points`. Throws when there's no route or it
  /// has fewer than two points.
  static List<GeoPoint> routeFromJson(dynamic json) {
    _throwIfRefused(json);
    final dynamic routes = (json as Map<dynamic, dynamic>)['routes'];
    final dynamic route = routes is List && routes.isNotEmpty
        ? routes.first
        : null;
    if (route is! Map) throw const ServerException();
    final List<GeoPoint> points;
    try {
      points = _routePoints(route);
    } on FormatException {
      throw const ServerException();
    }
    if (points.length < 2) throw const ServerException();
    return points;
  }

  static List<GeoPoint> _routePoints(Map<dynamic, dynamic> route) {
    final dynamic polyline = route['polyline'];
    if (polyline is Map) {
      if (jsonString(polyline['encodedPolyline']) case final String encoded) {
        return decodePolyline(encoded);
      }
      final dynamic geoJson = polyline['geoJsonLinestring'];
      final dynamic coordinates = geoJson is Map
          ? geoJson['coordinates']
          : null;
      if (coordinates is List) return _geoJsonPoints(coordinates);
    }
    final dynamic overview = route['overview_polyline'];
    if (overview is Map) {
      if (jsonString(overview['points']) case final String encoded) {
        return decodePolyline(encoded);
      }
    }
    return const <GeoPoint>[];
  }

  static List<GeoPoint> _geoJsonPoints(List<dynamic> coordinates) => <GeoPoint>[
    for (final dynamic pair in coordinates)
      if (pair is List && pair.length >= 2)
        if (jsonGeoPoint(<String, dynamic>{'lng': pair[0], 'lat': pair[1]})
            case final GeoPoint point)
          point,
  ];

  /// Not a map, a Google `error` object, or a `status` other than OK /
  /// ZERO_RESULTS (`REQUEST_DENIED`, `OVER_QUERY_LIMIT`, …), or the
  /// backend's own `{ error: "…" }` / `{ errors: [...] }`.
  static void _throwIfRefused(dynamic json) {
    if (json is! Map) throw const ServerException();
    if (json['error'] != null || json['errors'] != null) {
      throw const ServerException();
    }
    final String? status = _status(json);
    if (status != null && status != 'OK' && status != 'ZERO_RESULTS') {
      throw const ServerException();
    }
  }

  static String? _status(Map<dynamic, dynamic> json) =>
      jsonString(json['status'])?.toUpperCase();

  /// Places (New) wraps text as `{ text, languageCode }`.
  static String? _text(dynamic value) =>
      value is Map ? jsonString(value['text']) : jsonString(value);
}
