import '../api/api_endpoints.dart';
import '../api/dio_consumer.dart';
import '../api/json_readers.dart';
import '../error/exceptions.dart';
import '../location/delivery_location.dart';
import '../location/geo_point.dart';

/// The places the backend exposes a zone id to a customer. Only ids are
/// read — the addresses and subscriptions features own the full models.
abstract class ZoneRemoteDataSource {
  /// Each saved address with its zone, in the backend's order; addresses
  /// without a usable id or zone are left out. Empty when there's none.
  Future<List<AddressZone>> addressZones();

  /// The zones covering [point]. Throws [NotFoundException] when it's
  /// outside every zone.
  Future<List<int>> zoneIdsAt(GeoPoint point);
}

class ZoneRemoteDataSourceImpl implements ZoneRemoteDataSource {
  final DioConsumer consumer;

  const ZoneRemoteDataSourceImpl({required this.consumer});

  /// `{ "addresses": [ { "id": 3, "zone_id": 1, ... } ] }`. Throws
  /// [ServerException] when the body has no `addresses` list.
  @override
  Future<List<AddressZone>> addressZones() async {
    final dynamic json = await consumer.get(ApiEndpoints.addressList);
    final dynamic addresses = json is Map ? json['addresses'] : null;
    if (addresses is! List) throw const ServerException();
    return <AddressZone>[
      for (final dynamic a in addresses)
        if (a is Map)
          if ((jsonInt(a['id']), jsonInt(a['zone_id'])) case (
            final int addressId,
            final int zoneId,
          ))
            (addressId: addressId, zoneId: zoneId),
    ];
  }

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
