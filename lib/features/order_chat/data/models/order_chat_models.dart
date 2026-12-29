import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/order_message.dart';

/// Parsers for the order chat endpoints. Each throws [ServerException] when
/// the body can't be what the endpoint promises.
abstract final class OrderChatModels {
  /// `{ order_id, can_send, other_party: { type, name }, messages: [...] }`.
  /// Unusable messages are skipped; a missing `can_send` reads as closed.
  static OrderChatPage pageFromJson(dynamic json) {
    final dynamic messages = json is Map ? json['messages'] : null;
    if (json is! Map || messages is! List) throw const ServerException();
    final dynamic party = json['other_party'];
    return OrderChatPage(
      canSend: jsonBool(json['can_send']) ?? false,
      otherPartyName: party is Map ? jsonString(party['name']) : null,
      messages: messages
          .map(_messageOrNull)
          .whereType<OrderMessage>()
          .toList(growable: false),
    );
  }

  /// The 201 body: `{ message: {...} }`.
  static OrderMessage sentFromJson(dynamic json) {
    final OrderMessage? message = json is Map
        ? _messageOrNull(json['message'])
        : null;
    if (message == null) throw const ServerException();
    return message;
  }

  static OrderMessage? _messageOrNull(dynamic json) {
    if (json is! Map) return null;
    final int? id = jsonInt(json['id']);
    final int? orderId = jsonInt(json['order_id']);
    if (id == null || orderId == null) return null;
    return OrderMessage(
      id: id,
      orderId: orderId,
      isMine: jsonString(json['sender_type']) == 'customer',
      body: jsonString(json['body']),
      hasImage: jsonString(json['image_url']) != null,
      readAt: _date(json['read_at']),
      createdAt: _date(json['created_at']),
    );
  }

  static DateTime? _date(dynamic value) =>
      DateTime.tryParse(jsonString(value) ?? '')?.toLocal();
}
