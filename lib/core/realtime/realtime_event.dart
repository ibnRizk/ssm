import 'package:equatable/equatable.dart';

import '../location/geo_point.dart';

/// Something changed on the server. Realtime only signals; REST stays the
/// source of truth, so every listener reacts by refetching.
sealed class RealtimeEvent extends Equatable {
  const RealtimeEvent();

  @override
  List<Object?> get props => [];
}

/// An event about one order.
sealed class OrderRealtimeEvent extends RealtimeEvent {
  final int orderId;

  const OrderRealtimeEvent(this.orderId);

  @override
  List<Object?> get props => [orderId];
}

/// `.ssm.order.status_changed`. Only versions newer than any already seen
/// for the order reach listeners — see `StatusVersionGate`.
final class OrderStatusChanged extends OrderRealtimeEvent {
  /// The canonical `ssm_status`, when the event carried it.
  final String? status;
  final int? statusVersion;

  const OrderStatusChanged(super.orderId, {this.status, this.statusVersion});

  @override
  List<Object?> get props => [orderId, status, statusVersion];
}

/// `.ssm.driver.assigned`.
final class DriverAssigned extends OrderRealtimeEvent {
  const DriverAssigned(super.orderId);
}

/// `.ssm.driver.location_updated`.
final class DriverLocationUpdated extends OrderRealtimeEvent {
  const DriverLocationUpdated(super.orderId);
}

/// An event about one door-to-door (customer-to-customer) parcel.
sealed class ParcelRealtimeEvent extends RealtimeEvent {
  final int parcelId;

  const ParcelRealtimeEvent(this.parcelId);

  @override
  List<Object?> get props => [parcelId];
}

/// `parcel.created`, `parcel.status_changed`, `parcel.driver_assigned`,
/// `parcel.cancelled`, `parcel.failed_delivery`, `parcel.return_started`,
/// `parcel.returned_to_sender`, `parcel.delivered` — all of them move the
/// status. Only versions newer than any already seen reach listeners.
final class ParcelStatusChanged extends ParcelRealtimeEvent {
  final String? status;
  final int? statusVersion;

  const ParcelStatusChanged(super.parcelId, {this.status, this.statusVersion});

  @override
  List<Object?> get props => [parcelId, status, statusVersion];
}

/// `parcel.driver_location_updated`, on `private-c2c-parcel.{id}.tracking`.
/// Carries the position itself, so the map can move without a refetch.
final class ParcelDriverLocationUpdated extends ParcelRealtimeEvent {
  final GeoPoint location;
  final double? heading;
  final DateTime? recordedAt;

  const ParcelDriverLocationUpdated(
    super.parcelId, {
    required this.location,
    this.heading,
    this.recordedAt,
  });

  @override
  List<Object?> get props => [parcelId, location, heading, recordedAt];
}

/// `.ssm.parcel.status_changed` on `private-customer.{id}` — an
/// admin-created **warehouse** parcel moved. Warehouse and door-to-door
/// parcel ids are separate id spaces, so this is its own event with its own
/// version gate. Only versions newer than any already seen reach listeners.
final class WarehouseParcelStatusChanged extends RealtimeEvent {
  final int parcelId;

  /// The raw `parcel_status`, e.g. `OUT_FOR_DELIVERY`.
  final String? status;
  final int? statusVersion;

  const WarehouseParcelStatusChanged(
    this.parcelId, {
    this.status,
    this.statusVersion,
  });

  @override
  List<Object?> get props => [parcelId, status, statusVersion];
}

/// `.ssm.order.message.created` on `private-customer.{id}` — a new message
/// in an order's chat with its store. Not an [OrderRealtimeEvent]: the
/// order itself didn't change.
final class OrderMessageCreated extends RealtimeEvent {
  final int orderId;

  /// The customer's own message, e.g. sent from another device.
  final bool fromCustomer;

  const OrderMessageCreated(this.orderId, {required this.fromCustomer});

  @override
  List<Object?> get props => [orderId, fromCustomer];
}

/// `.ssm.notification.created`.
final class NotificationCreated extends RealtimeEvent {
  /// The inbox's unread count after it, when the event carried it.
  final int? unreadCount;

  /// The notification's `type` (e.g. `ssm.pharmacy.request_quoted`) and
  /// what it's about, when the event carried them — lets an open screen
  /// refresh only for its own record.
  final String? type;
  final String? entityType;
  final String? entityId;

  const NotificationCreated({
    this.unreadCount,
    this.type,
    this.entityType,
    this.entityId,
  });

  @override
  List<Object?> get props => [unreadCount, type, entityType, entityId];
}

/// The socket came back after a drop. Events sent meanwhile were missed,
/// so every listener should refetch what it shows.
final class RealtimeReconnected extends RealtimeEvent {
  const RealtimeReconnected();
}
