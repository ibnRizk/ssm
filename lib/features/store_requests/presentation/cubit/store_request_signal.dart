import '../../../../core/push/notification_target.dart';
import '../../../../core/push/push_payload.dart';
import '../../../../core/realtime/realtime_event.dart';

/// A notification about a store request (`ssm.store_request.quoted`,
/// `.rejected`, `.expired`…), from the socket or a foreground push — the
/// push arrives as `data` only, with `entity_type` / `entity_id`.
class StoreRequestSignal {
  /// Which request, when the notification said; null for "one of them".
  final int? requestId;

  const StoreRequestSignal(this.requestId);

  /// Null when the notification is about something else.
  static StoreRequestSignal? of({
    String? type,
    String? entityType,
    String? entityId,
  }) {
    final NotificationTarget target = NotificationTarget.resolve(
      entityType: entityType,
      entityId: entityId,
      type: type,
    );
    if (target case StoreRequestTarget(:final int requestId)) {
      return StoreRequestSignal(requestId);
    }
    final bool storeRequestType =
        type?.trim().toLowerCase().startsWith(storeRequestTypePrefix) ?? false;
    return target is InboxTarget && storeRequestType
        ? const StoreRequestSignal(null)
        : null;
  }

  static StoreRequestSignal? ofEvent(RealtimeEvent event) => switch (event) {
    NotificationCreated(:final type, :final entityType, :final entityId) => of(
      type: type,
      entityType: entityType,
      entityId: entityId,
    ),
    _ => null,
  };

  static StoreRequestSignal? ofPush(PushPayload push) =>
      of(type: push.type, entityType: push.entityType, entityId: push.entityId);

  /// About [id], or about an unnamed request (which might be [id]).
  bool concerns(int id) => requestId == null || requestId == id;
}
