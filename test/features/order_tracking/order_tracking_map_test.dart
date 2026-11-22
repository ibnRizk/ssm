import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/route_leg.dart';
import 'package:ssm/features/order_tracking/data/models/order_tracking_models.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_route_leg.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_status.dart';
import 'package:ssm/features/order_tracking/domain/entities/order_tracking.dart';
import 'package:ssm/features/order_tracking/presentation/cubit/order_tracking_state.dart';

const GeoPoint _store = GeoPoint(latitude: 21.2146, longitude: 41.633);
const GeoPoint _home = GeoPoint(latitude: 21.22, longitude: 41.64);
const GeoPoint _courier = GeoPoint(latitude: 21.21, longitude: 41.62);

void main() {
  group('parsing the map points', () {
    test('order/track: the store and a JSON-encoded delivery address', () {
      final OrderSummary summary = OrderTrackingModels.summaryFromJson(
        <String, dynamic>{
          'id': 7,
          'store': <String, dynamic>{
            'name': 'Al Baik',
            'latitude': '21.2146',
            'longitude': '41.633',
          },
          'delivery_address':
              '{"address":"Al Shifa","latitude":"21.22","longitude":"41.64"}',
        },
      );

      expect(summary.storeLocation, _store);
      expect(summary.destination, _home);
    });

    test('order/track without coordinates still parses', () {
      final OrderSummary summary = OrderTrackingModels.summaryFromJson(
        <String, dynamic>{
          'id': 7,
          'store': <String, dynamic>{'name': 'Al Baik'},
          'delivery_address': <String, dynamic>{'latitude': 0, 'longitude': 0},
        },
      );

      expect(summary.storeLocation, isNull);
      expect(summary.destination, isNull);
    });

    test('tracking: pickup as a point, or as one under location', () {
      expect(
        OrderTrackingModels.trackingFromJson(<String, dynamic>{
          'order_id': 7,
          'pickup': <String, dynamic>{'latitude': 21.2146, 'longitude': 41.633},
        }).pickup,
        _store,
      );
      expect(
        OrderTrackingModels.trackingFromJson(<String, dynamic>{
          'order_id': 7,
          'pickup': <String, dynamic>{
            'name': 'Al Baik',
            'location': <String, dynamic>{'lat': 21.2146, 'lng': 41.633},
          },
        }).pickup,
        _store,
      );
      expect(
        OrderTrackingModels.trackingFromJson(<String, dynamic>{
          'order_id': 7,
          'pickup': null,
        }).pickup,
        isNull,
      );
    });
  });

  group('orderRouteLeg', () {
    test('courier accepted: from the courier to the store', () {
      expect(
        orderRouteLeg(
          status: OrderStatus.driverAccepted,
          store: _store,
          destination: _home,
          courier: _courier,
        ),
        const RouteLeg(
          stage: 'to_store',
          origin: _courier,
          destination: _store,
        ),
      );
    });

    test('picked up / on the way: store to the customer, one leg', () {
      final RouteLeg? pickedUp = orderRouteLeg(
        status: OrderStatus.pickedUp,
        store: _store,
        destination: _home,
        courier: _courier,
      );
      final RouteLeg? onTheWay = orderRouteLeg(
        status: OrderStatus.outForDelivery,
        store: _store,
        destination: _home,
        courier: _courier,
      );

      expect(
        pickedUp,
        const RouteLeg(stage: 'delivery', origin: _store, destination: _home),
      );
      expect(onTheWay?.id, pickedUp?.id);
    });

    test('without the store, the delivery leg starts at the courier', () {
      expect(
        orderRouteLeg(
          status: OrderStatus.outForDelivery,
          destination: _home,
          courier: _courier,
        )?.origin,
        _courier,
      );
    });

    test('no leg before a courier, after delivery, or without the end', () {
      for (final OrderStatus status in <OrderStatus>[
        OrderStatus.pendingMerchant,
        OrderStatus.preparing,
        OrderStatus.dispatching,
        OrderStatus.delivered,
        OrderStatus.cancelled,
      ]) {
        expect(
          orderRouteLeg(
            status: status,
            store: _store,
            destination: _home,
            courier: _courier,
          ),
          isNull,
          reason: '$status',
        );
      }
      expect(
        orderRouteLeg(status: OrderStatus.driverAccepted, courier: _courier),
        isNull,
      );
      expect(
        orderRouteLeg(status: OrderStatus.outForDelivery, store: _store),
        isNull,
      );
    });
  });

  group('OrderTrackingLoaded', () {
    OrderTrackingLoaded loaded({
      required OrderStatus status,
      bool trackingAllowed = true,
      GeoPoint? livePickup,
      GeoPoint? storeLocation = _store,
      GeoPoint? destination = _home,
      GeoPoint? courier = _courier,
    }) => OrderTrackingLoaded(
      summary: OrderSummary(
        id: 7,
        storeLocation: storeLocation,
        destination: destination,
      ),
      lines: const <OrderLine>[],
      status: status,
      tracking: OrderTracking(
        orderId: 7,
        status: status,
        trackingAllowed: trackingAllowed,
        pickup: livePickup,
        location: courier == null
            ? null
            : DriverLocation(point: courier, isFresh: true),
      ),
    );

    test('shows the map only while a courier is on the road', () {
      expect(loaded(status: OrderStatus.driverAccepted).showsMap, isTrue);
      expect(loaded(status: OrderStatus.outForDelivery).showsMap, isTrue);
      expect(loaded(status: OrderStatus.preparing).showsMap, isFalse);
      expect(loaded(status: OrderStatus.delivered).showsMap, isFalse);
    });

    test('no map without a single coordinate to show', () {
      expect(
        loaded(
          status: OrderStatus.outForDelivery,
          storeLocation: null,
          destination: null,
          courier: null,
        ).showsMap,
        isFalse,
      );
    });

    test('the live pickup wins over the order\'s store', () {
      const GeoPoint live = GeoPoint(latitude: 21.3, longitude: 41.7);
      expect(
        loaded(status: OrderStatus.driverAccepted, livePickup: live).mapStore,
        live,
      );
    });

    test('the courier is hidden while the server disallows tracking', () {
      expect(
        loaded(
          status: OrderStatus.outForDelivery,
          trackingAllowed: false,
        ).courierPoint,
        isNull,
      );
    });
  });
}
