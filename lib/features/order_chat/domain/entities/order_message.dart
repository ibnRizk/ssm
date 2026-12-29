import 'package:equatable/equatable.dart';

/// One message between the customer and the store on an order: text, a
/// photo, or both.
class OrderMessage extends Equatable {
  /// The longest text the server takes.
  static const int maxBodyLength = 2000;

  /// The server's limit for the attached photo.
  static const int maxPhotoBytes = 5 * 1024 * 1024;

  /// Rises with each message, so it also orders them.
  final int id;
  final int orderId;

  /// Sent by the customer rather than the store.
  final bool isMine;
  final String? body;
  final bool hasImage;

  /// When the other side read it; null until then.
  final DateTime? readAt;
  final DateTime? createdAt;

  const OrderMessage({
    required this.id,
    required this.orderId,
    required this.isMine,
    this.body,
    this.hasImage = false,
    this.readAt,
    this.createdAt,
  });

  @override
  List<Object?> get props => [
    id,
    orderId,
    isMine,
    body,
    hasImage,
    readAt,
    createdAt,
  ];
}

/// Part of an order's conversation, oldest first.
class OrderChatPage extends Equatable {
  /// Whether the customer may write: from the store accepting the order
  /// until it's delivered or cancelled. Reading is always allowed.
  final bool canSend;

  /// The store's name.
  final String? otherPartyName;
  final List<OrderMessage> messages;

  const OrderChatPage({
    required this.canSend,
    required this.messages,
    this.otherPartyName,
  });

  @override
  List<Object?> get props => [canSend, otherPartyName, messages];
}
