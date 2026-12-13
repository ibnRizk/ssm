import '../api/api_endpoints.dart';
import '../api/dio_consumer.dart';
import '../api/json_readers.dart';
import '../error/exceptions.dart';
import '../location/geo_point.dart';
import 'delivery_point.dart';

abstract class DeliveryPointRemoteDataSource {
  /// `POST /customer/checkout/current-location`. A pin outside the store's
  /// zone throws [ServerException] with [deliveryOutOfZoneCode] (HTTP 422),
  /// an unknown store [NotFoundException].
  Future<DeliveryPoint> check({required int storeId, required GeoPoint point});
}

class DeliveryPointRemoteDataSourceImpl
    implements DeliveryPointRemoteDataSource {
  final DioConsumer consumer;

  const DeliveryPointRemoteDataSourceImpl({required this.consumer});

  @override
  Future<DeliveryPoint> check({
    required int storeId,
    required GeoPoint point,
  }) async => DeliveryPointModel.fromJson(
    await consumer.post(
      ApiEndpoints.checkoutCurrentLocation,
      body: <String, dynamic>{
        'store_id': storeId,
        'latitude': point.latitude,
        'longitude': point.longitude,
        'order_type': 'delivery',
      },
    ),
    storeId: storeId,
    sent: point,
  );
}

/// `{ deliverable, store_id, zone_id, address, latitude, longitude,
/// distance_km, distance_source, delivery_charge, currency, order_address:
/// { address_type, address, latitude, longitude, contact_person_name,
/// contact_person_number, distance } }`.
abstract final class DeliveryPointModel {
  /// Throws [ServerException] when the body isn't deliverable, or lacks the
  /// distance or fee — a partial answer must never price an order.
  static DeliveryPoint fromJson(
    dynamic json, {
    required int storeId,
    required GeoPoint sent,
  }) {
    if (json is! Map || jsonBool(json['deliverable']) == false) {
      throw const ServerException(code: deliveryOutOfZoneCode);
    }
    final dynamic order = json['order_address'];
    final Map<dynamic, dynamic> orderAddress = order is Map
        ? order
        : const <dynamic, dynamic>{};
    final double? distance =
        jsonDouble(orderAddress['distance']) ?? jsonDouble(json['distance_km']);
    final double? fee = jsonDouble(json['delivery_charge']);
    if (distance == null || fee == null) throw const ServerException();
    return DeliveryPoint(
      storeId: jsonInt(json['store_id']) ?? storeId,
      zoneId: jsonInt(json['zone_id']),
      address:
          jsonString(orderAddress['address']) ??
          jsonString(json['address']) ??
          '${sent.latitude}, ${sent.longitude}',
      location:
          jsonLatLng(orderAddress['latitude'], orderAddress['longitude']) ??
          jsonLatLng(json['latitude'], json['longitude']) ??
          sent,
      distanceKm: distance,
      isStraightLine:
          jsonString(json['distance_source'])?.toLowerCase() == 'straight_line',
      deliveryCharge: fee,
      currency: jsonString(json['currency']) ?? 'SAR',
      contactPersonName: jsonString(orderAddress['contact_person_name']),
      contactPersonNumber: jsonString(orderAddress['contact_person_number']),
    );
  }
}
