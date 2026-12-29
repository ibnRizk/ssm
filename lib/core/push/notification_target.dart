import 'package:equatable/equatable.dart';

/// The notification `type`s about a store request (`ssm.store_request.quoted`,
/// `.rejected`, `.expired`).
const String storeRequestTypePrefix = 'ssm.store_request.';

/// The notification `type` of a new message from an order's store. Its
/// entity is the order.
const String orderMessageType = 'ssm.order.message';

/// Where tapping a notification leads — from a push (any app state) or an
/// inbox row. Resolved from the backend's `entity_type` / `entity_id`, and
/// the notification `type` when the entity doesn't settle it.
sealed class NotificationTarget extends Equatable {
  const NotificationTarget();

  /// Spellings vary across the backend (`order`, `orders`,
  /// `App\Models\Order`, `PharmacyRequest`, `pharmacy_request`), so the
  /// entity type is reduced to bare lowercase letters before matching.
  /// When it names nothing known, a `type` of `ssm.parcel.*` (warehouse
  /// parcel) or `ssm.pharmacy.*` decides. Anything unknown — or a known
  /// type without a usable id — opens the inbox (warehouse parcels: their
  /// tab), never a wrong screen.
  ///
  /// [parcelId] and [pharmacyRequestId] are the dedicated ids some payloads
  /// carry (`parcel_id`, `pharmacy_request_id` / `request_id`); they back
  /// up [entityId] for their own kind only.
  factory NotificationTarget.resolve({
    String? entityType,
    String? entityId,
    String? type,
    String? parcelId,
    String? pharmacyRequestId,
  }) {
    final String entity = _normalize(entityType);
    final int? id = _id(entityId);
    final String kind = type?.trim().toLowerCase() ?? '';

    NotificationTarget warehouseParcel() => switch (id ?? _id(parcelId)) {
      final int parcel => ParcelTarget(parcel),
      null => const ParcelsTarget(),
    };
    NotificationTarget pharmacyRequest() =>
        switch (id ?? _id(pharmacyRequestId)) {
          final int request => PharmacyRequestTarget(request),
          null => const InboxTarget(),
        };

    return switch (entity) {
      'order' || 'orders' when id != null && kind == orderMessageType =>
        OrderChatTarget(id),
      'order' || 'orders' when id != null => OrderTarget(id),
      // `c2c_parcel` / `SsmC2cParcel` — digits are stripped, hence `cc`.
      'ccparcel' ||
      'ccparcels' ||
      'ssmccparcel' when id != null => C2cParcelTarget(id),
      'parcel' ||
      'parcels' ||
      'ssmparcel' ||
      'warehouseparcel' => warehouseParcel(),
      'pharmacyrequest' ||
      'pharmacyrequests' ||
      'ssmpharmacyrequest' => pharmacyRequest(),
      'storerequest' ||
      'storerequests' ||
      'ssmstorerequest' when id != null => StoreRequestTarget(id),
      'subscription' || 'subscriptions' => const SubscriptionsTarget(),
      _ when kind.startsWith('ssm.parcel.') => warehouseParcel(),
      _ when kind.startsWith('ssm.pharmacy.') => pharmacyRequest(),
      _ when kind.startsWith(storeRequestTypePrefix) && id != null =>
        StoreRequestTarget(id),
      _ => const InboxTarget(),
    };
  }

  static String _normalize(String? raw) {
    if (raw == null) return '';
    // Keep only the class name of a namespaced model (`App\Models\Order`).
    final String last = raw.split(RegExp(r'[\\/.]')).last;
    return last.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  }

  static int? _id(String? raw) => int.tryParse(raw?.trim() ?? '');

  @override
  List<Object?> get props => [];
}

/// The order's tracking screen — the app's order-details screen.
final class OrderTarget extends NotificationTarget {
  final int orderId;

  const OrderTarget(this.orderId);

  @override
  List<Object?> get props => [orderId];
}

/// The order's chat with its store.
final class OrderChatTarget extends NotificationTarget {
  final int orderId;

  const OrderChatTarget(this.orderId);

  @override
  List<Object?> get props => [orderId];
}

/// One door-to-door parcel's tracking screen (`entity_type = c2c_parcel`).
final class C2cParcelTarget extends NotificationTarget {
  final int parcelId;

  const C2cParcelTarget(this.parcelId);

  @override
  List<Object?> get props => [parcelId];
}

/// One admin-created (warehouse) parcel's details screen.
final class ParcelTarget extends NotificationTarget {
  final int parcelId;

  const ParcelTarget(this.parcelId);

  @override
  List<Object?> get props => [parcelId];
}

/// The Parcels tab — for a warehouse-parcel notification without an id.
final class ParcelsTarget extends NotificationTarget {
  const ParcelsTarget();
}

/// One pharmacy request's details — its quote, or why it was declined.
final class PharmacyRequestTarget extends NotificationTarget {
  final int requestId;

  const PharmacyRequestTarget(this.requestId);

  @override
  List<Object?> get props => [requestId];
}

/// One store request's details — its quote, or why it was declined.
final class StoreRequestTarget extends NotificationTarget {
  final int requestId;

  const StoreRequestTarget(this.requestId);

  @override
  List<Object?> get props => [requestId];
}

final class SubscriptionsTarget extends NotificationTarget {
  const SubscriptionsTarget();
}

final class InboxTarget extends NotificationTarget {
  const InboxTarget();
}
