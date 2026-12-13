import '../api/api_endpoints.dart';
import '../api/dio_consumer.dart';
import '../api/json_readers.dart';
import '../error/exceptions.dart';
import '../location/geo_point.dart';

/// Where the backend tells a customer which zone a point is in.
abstract class ZoneRemoteDataSource {
  /// The zones covering [point]. Throws [NotFoundException] when it's
  /// outside every zone.
  Future<List<int>> zoneIdsAt(GeoPoint point);
}

class ZoneRemoteDataSourceImpl implements ZoneRemoteDataSource {
  final DioConsumer consumer;

  const ZoneRemoteDataSourceImpl({required this.consumer});

  /// `{ "zone_id": "[8]", "zone_data": [...] }` — the ids come JSON-encoded
  /// in a string. Throws [ServerException] when there's no usable id.
  @override
  Future<List<int>> zoneIdsAt(GeoPoint point) async {
    final dynamic json = await consumer.get(
      ApiEndpoints.zoneAt,
      queryParameters: <String, dynamic>{
        'lat': point.latitude,
        'lng': point.longitude,
      },
    );
    final dynamic ids = jsonDecodedIfString(
      json is Map ? json['zone_id'] : null,
    );
    final List<int> zoneIds = ids is List
        ? ids.map(jsonInt).whereType<int>().toList(growable: false)
        : const <int>[];
    if (zoneIds.isEmpty) throw const ServerException();
    return zoneIds;
  }
}
