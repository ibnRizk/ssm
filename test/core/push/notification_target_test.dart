import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/push/notification_target.dart';

void main() {
  group('NotificationTarget.resolve — door-to-door parcels', () {
    test('`c2c_parcel` opens that parcel', () {
      expect(
        NotificationTarget.resolve(entityType: 'c2c_parcel', entityId: '12'),
        const C2cParcelTarget(12),
      );
    });

    test('the namespaced model opens it too', () {
      expect(
        NotificationTarget.resolve(
          entityType: r'App\Models\SsmC2cParcel',
          entityId: '12',
        ),
        const C2cParcelTarget(12),
      );
    });

    test('without an id it falls back to the inbox', () {
      expect(
        NotificationTarget.resolve(entityType: 'c2c_parcel'),
        const InboxTarget(),
      );
    });

    test('a warehouse parcel with an id opens its details, not C2C', () {
      expect(
        NotificationTarget.resolve(entityType: 'parcel', entityId: '3'),
        const ParcelTarget(3),
      );
    });
  });

  group('NotificationTarget.resolve — warehouse parcels', () {
    test('every entity spelling opens the parcel', () {
      for (final String spelling in <String>[
        'parcel',
        'ssm_parcel',
        'SsmParcel',
        'warehouse_parcel',
        r'App\Models\SsmParcel',
      ]) {
        expect(
          NotificationTarget.resolve(entityType: spelling, entityId: '23'),
          const ParcelTarget(23),
          reason: spelling,
        );
      }
    });

    test('an ssm.parcel.* type decides when the entity says nothing', () {
      for (final String type in <String>[
        'ssm.parcel.arrived',
        'ssm.parcel.delivery_failed',
        'ssm.parcel.returned_to_warehouse',
        'ssm.parcel.out_for_delivery',
      ]) {
        expect(
          NotificationTarget.resolve(type: type, entityId: '23'),
          const ParcelTarget(23),
          reason: type,
        );
      }
    });

    test('falls back to parcel_id, then to the tab', () {
      expect(
        NotificationTarget.resolve(type: 'ssm.parcel.arrived', parcelId: '9'),
        const ParcelTarget(9),
      );
      expect(
        NotificationTarget.resolve(type: 'ssm.parcel.arrived'),
        const ParcelsTarget(),
      );
    });

    test('a C2C entity wins over an ssm.parcel.* type', () {
      expect(
        NotificationTarget.resolve(
          entityType: 'c2c_parcel',
          entityId: '13',
          type: 'ssm.parcel.status_changed',
        ),
        const C2cParcelTarget(13),
      );
    });
  });

  group('NotificationTarget.resolve — pharmacy requests', () {
    test('every entity spelling opens the request', () {
      for (final String spelling in <String>[
        'pharmacy_request',
        'PharmacyRequest',
        'ssm_pharmacy_request',
        r'App\Models\SsmPharmacyRequest',
      ]) {
        expect(
          NotificationTarget.resolve(entityType: spelling, entityId: '13'),
          const PharmacyRequestTarget(13),
          reason: spelling,
        );
      }
    });

    test('the four ssm.pharmacy.* types decide when the entity is unknown', () {
      for (final String type in <String>[
        'ssm.pharmacy.request_quoted',
        'ssm.pharmacy.request_rejected',
        'ssm.pharmacy.quote_accepted',
        'ssm.pharmacy.quote_rejected',
      ]) {
        expect(
          NotificationTarget.resolve(type: type, entityId: '13'),
          const PharmacyRequestTarget(13),
          reason: type,
        );
      }
    });

    test('falls back to pharmacy_request_id; no id opens the inbox', () {
      expect(
        NotificationTarget.resolve(
          type: 'ssm.pharmacy.request_quoted',
          pharmacyRequestId: '6',
        ),
        const PharmacyRequestTarget(6),
      );
      expect(
        NotificationTarget.resolve(type: 'ssm.pharmacy.request_quoted'),
        const InboxTarget(),
      );
    });

    test('a parcel id never stands in for a request id', () {
      expect(
        NotificationTarget.resolve(
          entityType: 'pharmacy_request',
          parcelId: '9',
        ),
        const InboxTarget(),
      );
    });
  });

  group('NotificationTarget.resolve — store requests', () {
    test('every entity spelling opens the request', () {
      for (final String spelling in <String>[
        'store_request',
        'StoreRequest',
        r'App\Models\StoreRequest',
      ]) {
        expect(
          NotificationTarget.resolve(entityType: spelling, entityId: '51'),
          const StoreRequestTarget(51),
          reason: spelling,
        );
      }
    });

    test('ssm.store_request.* type with id opens the request', () {
      for (final String type in <String>[
        'ssm.store_request.quoted',
        'ssm.store_request.rejected',
        'ssm.store_request.expired',
      ]) {
        expect(
          NotificationTarget.resolve(type: type, entityId: '51'),
          const StoreRequestTarget(51),
          reason: type,
        );
      }
    });

    test('ssm.store_request.* type without id falls back to InboxTarget', () {
      expect(
        NotificationTarget.resolve(type: 'ssm.store_request.quoted'),
        const InboxTarget(),
      );
    });

    test('entity store_request without id falls back to InboxTarget', () {
      expect(
        NotificationTarget.resolve(entityType: 'store_request'),
        const InboxTarget(),
      );
    });
  });

  group('ssm.order.message', () {
    test("opens the order's chat", () {
      expect(
        NotificationTarget.resolve(
          type: 'ssm.order.message',
          entityType: 'order',
          entityId: '9',
        ),
        const OrderChatTarget(9),
      );
    });

    test('any other order notification still opens the order', () {
      expect(
        NotificationTarget.resolve(
          type: 'ssm.order.delivered',
          entityType: 'order',
          entityId: '9',
        ),
        const OrderTarget(9),
      );
    });
  });
}
