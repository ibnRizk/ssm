import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/realtime/realtime_event.dart';
import 'package:ssm/core/realtime/realtime_event_parser.dart';
import 'package:ssm/core/realtime/status_version_gate.dart';

void main() {
  group('parseRealtimeEvent — warehouse parcels', () {
    test('ssm.parcel.status_changed reads id, status and version', () {
      for (final String name in <String>[
        'ssm.parcel.status_changed',
        '.ssm.parcel.status_changed',
      ]) {
        expect(
          parseRealtimeEvent(
            name: name,
            channelName: 'private-customer.10012',
            data: <String, dynamic>{
              'parcel_id': 23,
              'parcel_tracking_number': 'SSM-P23',
              'parcel_status': 'OUT_FOR_DELIVERY',
              'previous_status': 'ARRIVED_AT_WAREHOUSE',
              'status_label': <String, dynamic>{
                'ar': 'خرج للتوصيل',
                'en': 'Out for delivery',
              },
              'status_version': '4',
            },
          ),
          const WarehouseParcelStatusChanged(
            23,
            status: 'OUT_FOR_DELIVERY',
            statusVersion: 4,
          ),
          reason: name,
        );
      }
    });

    test('is not mistaken for a door-to-door parcel event', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.parcel.status_changed',
          channelName: null,
          data: <String, dynamic>{'parcel_id': 23},
        ),
        isA<WarehouseParcelStatusChanged>(),
      );
    });

    test('without a parcel id it is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.parcel.status_changed',
          channelName: 'private-customer.1',
          data: <String, dynamic>{'parcel_status': 'DELIVERED'},
        ),
        isNull,
      );
    });
  });

  group('parseRealtimeEvent — notification.created', () {
    test('carries the type and entity, top-level or nested', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.notification.created',
          channelName: null,
          data: <String, dynamic>{
            'unread_count': 3,
            'notification': <String, dynamic>{
              'type': 'ssm.pharmacy.request_quoted',
              'entity': <String, dynamic>{'type': 'pharmacy_request', 'id': 13},
            },
          },
        ),
        const NotificationCreated(
          unreadCount: 3,
          type: 'ssm.pharmacy.request_quoted',
          entityType: 'pharmacy_request',
          entityId: '13',
        ),
      );
      expect(
        parseRealtimeEvent(
          name: 'ssm.notification.created',
          channelName: null,
          data: <String, dynamic>{
            'type': 'ssm.parcel.arrived',
            'entity_type': 'ssm_parcel',
            'entity_id': '23',
          },
        ),
        const NotificationCreated(
          type: 'ssm.parcel.arrived',
          entityType: 'ssm_parcel',
          entityId: '23',
        ),
      );
    });

    test('a bare event still parses', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.notification.created',
          channelName: null,
          data: null,
        ),
        const NotificationCreated(),
      );
    });
  });

  group('parseRealtimeEvent — door-to-door parcels', () {
    test('every status event reads as a status change', () {
      for (final String name in <String>[
        'parcel.created',
        'parcel.status_changed',
        'parcel.driver_assigned',
        'parcel.cancelled',
        'parcel.failed_delivery',
        'parcel.return_started',
        'parcel.returned_to_sender',
        '.parcel.delivered',
      ]) {
        expect(
          parseRealtimeEvent(
            name: name,
            channelName: null,
            data: <String, dynamic>{
              'parcel_id': 12,
              'status': 'picked_up',
              'status_version': 7,
            },
          ),
          const ParcelStatusChanged(12, status: 'picked_up', statusVersion: 7),
          reason: name,
        );
      }
    });

    test('a driver location carries the position', () {
      expect(
        parseRealtimeEvent(
          name: 'parcel.driver_location_updated',
          channelName: 'private-c2c-parcel.12.tracking',
          data: <String, dynamic>{
            'driver_id': 4,
            'latitude': '30.05',
            'longitude': 31.24,
            'heading': 90,
            'recorded_at': '2026-10-08T12:05:00Z',
          },
        ),
        ParcelDriverLocationUpdated(
          12,
          location: const GeoPoint(latitude: 30.05, longitude: 31.24),
          heading: 90,
          recordedAt: DateTime.utc(2026, 10, 8, 12, 5),
        ),
      );
    });

    test('a location without coordinates is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'parcel.driver_location_updated',
          channelName: 'private-c2c-parcel.12.tracking',
          data: <String, dynamic>{'latitude': 30.05},
        ),
        isNull,
      );
    });

    test('a location with a NaN coordinate is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'parcel.driver_location_updated',
          channelName: 'private-c2c-parcel.12.tracking',
          data: <String, dynamic>{'latitude': 'NaN', 'longitude': 31.24},
        ),
        isNull,
      );
    });

    test('a location out of range is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'parcel.driver_location_updated',
          channelName: 'private-c2c-parcel.12.tracking',
          data: <String, dynamic>{'latitude': 300, 'longitude': 31.24},
        ),
        isNull,
      );
    });

    test('an unset 0,0 location is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'parcel.driver_location_updated',
          channelName: 'private-c2c-parcel.12.tracking',
          data: <String, dynamic>{'latitude': 0, 'longitude': 0},
        ),
        isNull,
      );
    });

    test('a status event without any parcel id is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'parcel.status_changed',
          channelName: 'private-customer.1',
          data: <String, dynamic>{'status': 'picked_up'},
        ),
        isNull,
      );
    });
  });

  group('parseRealtimeEvent', () {
    test('status_changed carries the order, status and version', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.order.status_changed',
          channelName: 'private-customer.1',
          data: <String, dynamic>{
            'order_id': 42,
            'ssm_status': 'picked_up',
            'status_version': '5',
          },
        ),
        const OrderStatusChanged(42, status: 'picked_up', statusVersion: 5),
      );
    });

    test("Echo's leading-dot spelling is accepted", () {
      expect(
        parseRealtimeEvent(
          name: '.ssm.driver.assigned',
          channelName: null,
          data: <String, dynamic>{'order_id': 42},
        ),
        const DriverAssigned(42),
      );
    });

    test('the order id may come from a nested order', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.driver.location_updated',
          channelName: null,
          data: <String, dynamic>{
            'order': <String, dynamic>{'id': 9},
          },
        ),
        const DriverLocationUpdated(9),
      );
    });

    test('the order id falls back to the private-order channel name', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.driver.location_updated',
          channelName: 'private-order.77',
          data: <String, dynamic>{'latitude': 24.7},
        ),
        const DriverLocationUpdated(77),
      );
    });

    test('an order event without any order id is dropped', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.order.status_changed',
          channelName: 'private-customer.1',
          data: const <String, dynamic>{},
        ),
        isNull,
      );
    });

    test('notification.created carries the unread count when sent', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.notification.created',
          channelName: 'private-customer.1',
          data: <String, dynamic>{'unread_count': 4},
        ),
        const NotificationCreated(unreadCount: 4),
      );
    });

    test('unknown events are ignored', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.something.else',
          channelName: null,
          data: null,
        ),
        isNull,
      );
    });
  });

  group('StatusVersionGate', () {
    test('admits a newer version', () {
      final StatusVersionGate gate = StatusVersionGate();

      expect(gate.admit(1, 3), isTrue);
      expect(gate.admit(1, 4), isTrue);
    });

    test('drops an older version', () {
      final StatusVersionGate gate = StatusVersionGate()..admit(1, 5);

      expect(gate.admit(1, 4), isFalse);
    });

    test('drops the duplicate copy of the same version', () {
      final StatusVersionGate gate = StatusVersionGate()..admit(1, 5);

      expect(gate.admit(1, 5), isFalse);
    });

    test('tracks each order on its own', () {
      final StatusVersionGate gate = StatusVersionGate()..admit(1, 5);

      expect(gate.admit(2, 1), isTrue);
    });

    test('always admits an event without a version', () {
      final StatusVersionGate gate = StatusVersionGate()..admit(1, 5);

      expect(gate.admit(1, null), isTrue);
    });

    test('reset forgets every version', () {
      final StatusVersionGate gate = StatusVersionGate()..admit(1, 5);
      gate.reset();

      expect(gate.admit(1, 2), isTrue);
    });
  });

  group('ssm.order.message.created', () {
    test('says which order, and that the store wrote it', () {
      expect(
        parseRealtimeEvent(
          name: '.ssm.order.message.created',
          channelName: 'private-customer.3',
          data: <String, dynamic>{
            'message': <String, dynamic>{
              'id': 5,
              'order_id': 9,
              'sender_type': 'merchant',
            },
          },
        ),
        const OrderMessageCreated(9, fromCustomer: false),
      );
    });

    test('is ignored without an order', () {
      expect(
        parseRealtimeEvent(
          name: 'ssm.order.message.created',
          channelName: 'private-customer.3',
          data: <String, dynamic>{},
        ),
        isNull,
      );
    });
  });
}
