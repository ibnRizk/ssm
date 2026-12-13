import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_remote_data_source.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/location/geo_point.dart';

import '../../helpers/fake_dio_consumer.dart';

const GeoPoint _sent = GeoPoint(latitude: 21.2215, longitude: 41.6279);

/// Sample 200 body matching the `POST /customer/checkout/current-location`
/// contract documented on the data source.
const Map<String, dynamic> _ok200 = <String, dynamic>{
  'deliverable': true,
  'store_id': 26,
  'zone_id': 2,
  'address': 'السلام, تربة',
  'latitude': 21.2215,
  'longitude': 41.6279,
  'distance_km': 2.986,
  'distance_source': 'road',
  'delivery_charge': 11.5,
  'currency': 'SAR',
  'order_address': <String, dynamic>{
    'address_type': 'current_location',
    'address': 'السلام, تربة',
    'latitude': '21.2215',
    'longitude': '41.6279',
    'contact_person_name': 'Ahmed Ali',
    'contact_person_number': '+966500000000',
    'distance': 2.986,
  },
};

void main() {
  group('DeliveryPointModel.fromJson', () {
    test('parses all fields from the full 200 body', () {
      final DeliveryPoint dp = DeliveryPointModel.fromJson(
        _ok200,
        storeId: 26,
        sent: _sent,
      );

      expect(dp.storeId, 26);
      expect(dp.zoneId, 2);
      expect(dp.address, 'السلام, تربة');
      expect(
        dp.location,
        const GeoPoint(latitude: 21.2215, longitude: 41.6279),
      );
      expect(dp.distanceKm, 2.986);
      expect(dp.isStraightLine, isFalse);
      expect(dp.deliveryCharge, 11.5);
      expect(dp.currency, 'SAR');
      expect(dp.contactPersonName, 'Ahmed Ali');
      expect(dp.contactPersonNumber, '+966500000000');
    });

    test('distance_source straight_line sets isStraightLine true', () {
      final Map<String, dynamic> json =
          Map<String, dynamic>.from(_ok200)..['distance_source'] = 'straight_line';

      final DeliveryPoint dp = DeliveryPointModel.fromJson(
        json,
        storeId: 26,
        sent: _sent,
      );

      expect(dp.isStraightLine, isTrue);
    });

    test('deliverable false throws ServerException with coordinates code', () {
      final Map<String, dynamic> json =
          Map<String, dynamic>.from(_ok200)..['deliverable'] = false;

      expect(
        () => DeliveryPointModel.fromJson(json, storeId: 26, sent: _sent),
        throwsA(
          isA<ServerException>().having(
            (ServerException e) => e.code,
            'code',
            deliveryOutOfZoneCode,
          ),
        ),
      );
    });

    test('missing delivery_charge throws ServerException', () {
      final Map<String, dynamic> json =
          Map<String, dynamic>.from(_ok200)..remove('delivery_charge');

      expect(
        () => DeliveryPointModel.fromJson(json, storeId: 26, sent: _sent),
        throwsA(isA<ServerException>()),
      );
    });

    test('missing distance in both order_address and root throws ServerException', () {
      final Map<String, dynamic> orderAddress = Map<String, dynamic>.from(
        _ok200['order_address'] as Map<String, dynamic>,
      )..remove('distance');
      final Map<String, dynamic> json = Map<String, dynamic>.from(_ok200)
        ..['order_address'] = orderAddress
        ..remove('distance_km');

      expect(
        () => DeliveryPointModel.fromJson(json, storeId: 26, sent: _sent),
        throwsA(isA<ServerException>()),
      );
    });

    test('missing address falls back to sent-point coordinates', () {
      final Map<String, dynamic> orderAddress = Map<String, dynamic>.from(
        _ok200['order_address'] as Map<String, dynamic>,
      )..remove('address');
      final Map<String, dynamic> json = Map<String, dynamic>.from(_ok200)
        ..['order_address'] = orderAddress
        ..remove('address');

      final DeliveryPoint dp = DeliveryPointModel.fromJson(
        json,
        storeId: 26,
        sent: _sent,
      );

      expect(dp.address, '${_sent.latitude}, ${_sent.longitude}');
    });

    test('non-map body throws ServerException with coordinates code', () {
      expect(
        () => DeliveryPointModel.fromJson('not a map', storeId: 26, sent: _sent),
        throwsA(
          isA<ServerException>().having(
            (ServerException e) => e.code,
            'code',
            deliveryOutOfZoneCode,
          ),
        ),
      );
    });
  });

  group('DeliveryPointRemoteDataSourceImpl.check', () {
    late FakeDioConsumer consumer;
    late DeliveryPointRemoteDataSourceImpl source;

    setUp(() {
      consumer = FakeDioConsumer();
      source = DeliveryPointRemoteDataSourceImpl(consumer: consumer);
    });

    test('POSTs to checkoutCurrentLocation with the correct body', () async {
      consumer.response = _ok200;

      await source.check(storeId: 26, point: _sent);

      expect(consumer.lastVerb, 'POST');
      expect(consumer.lastPath, ApiEndpoints.checkoutCurrentLocation);
      expect(consumer.lastBody, <String, dynamic>{
        'store_id': 26,
        'latitude': _sent.latitude,
        'longitude': _sent.longitude,
        'order_type': 'delivery',
      });
    });

    test('passes storeId and coordinates from the call arguments', () async {
      consumer.response = _ok200;
      const GeoPoint other = GeoPoint(latitude: 24.7136, longitude: 46.6753);

      await source.check(storeId: 99, point: other);

      expect(consumer.lastBody, containsPair('store_id', 99));
      expect(consumer.lastBody, containsPair('latitude', other.latitude));
      expect(consumer.lastBody, containsPair('longitude', other.longitude));
    });
  });
}
