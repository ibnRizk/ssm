import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/media/picked_photo.dart';
import '../../domain/entities/order_message.dart';

sealed class OrderChatState extends Equatable {
  const OrderChatState();

  @override
  List<Object?> get props => [];
}

final class OrderChatLoading extends OrderChatState {
  const OrderChatLoading();
}

final class OrderChatError extends OrderChatState {
  final Failure failure;

  const OrderChatError(this.failure);

  @override
  List<Object?> get props => [failure];
}

final class OrderChatLoaded extends OrderChatState {
  final bool canSend;
  final String? storeName;

  /// Oldest first.
  final List<OrderMessage> messages;

  /// Written here but not on the server (yet), in sending order; shown
  /// after [messages].
  final List<OutgoingMessage> outgoing;

  final bool hasOlder;
  final bool loadingOlder;

  /// The photo waiting to go with the next message.
  final PickedPhoto? attachment;

  /// The camera or gallery is open.
  final bool picking;

  /// Photos sent from this screen, by message id — shown from the device
  /// instead of downloading them back.
  final Map<int, String> localPhotos;

  /// One-shot feedback; any later state clears it.
  final OrderChatNotice? notice;

  const OrderChatLoaded({
    required this.canSend,
    required this.messages,
    this.storeName,
    this.outgoing = const <OutgoingMessage>[],
    this.hasOlder = false,
    this.loadingOlder = false,
    this.attachment,
    this.picking = false,
    this.localPhotos = const <int, String>{},
    this.notice,
  });

  bool get isEmpty => messages.isEmpty && outgoing.isEmpty;

  /// [attachment] takes a function, so null can clear it. [notice] is
  /// dropped unless a new one is passed.
  OrderChatLoaded copyWith({
    bool? canSend,
    String? storeName,
    List<OrderMessage>? messages,
    List<OutgoingMessage>? outgoing,
    bool? hasOlder,
    bool? loadingOlder,
    PickedPhoto? Function()? attachment,
    bool? picking,
    Map<int, String>? localPhotos,
    OrderChatNotice? notice,
  }) => OrderChatLoaded(
    canSend: canSend ?? this.canSend,
    storeName: storeName ?? this.storeName,
    messages: messages ?? this.messages,
    outgoing: outgoing ?? this.outgoing,
    hasOlder: hasOlder ?? this.hasOlder,
    loadingOlder: loadingOlder ?? this.loadingOlder,
    attachment: attachment == null ? this.attachment : attachment(),
    picking: picking ?? this.picking,
    localPhotos: localPhotos ?? this.localPhotos,
    notice: notice,
  );

  @override
  List<Object?> get props => [
    canSend,
    storeName,
    messages,
    outgoing,
    hasOlder,
    loadingOlder,
    attachment,
    picking,
    localPhotos,
    notice,
  ];
}

/// A message on its way, or one that didn't get through.
class OutgoingMessage extends Equatable {
  /// Only this screen's; the server gives the real one.
  final int localId;
  final String? body;
  final PickedPhoto? photo;
  final DateTime createdAt;
  final bool failed;

  const OutgoingMessage({
    required this.localId,
    required this.createdAt,
    this.body,
    this.photo,
    this.failed = false,
  });

  OutgoingMessage withFailed(bool failed) => OutgoingMessage(
    localId: localId,
    createdAt: createdAt,
    body: body,
    photo: photo,
    failed: failed,
  );

  /// Whether [message] could be this one, stored although its answer never
  /// reached the app.
  bool matches(OrderMessage message) =>
      message.isMine &&
      message.body == body &&
      message.hasImage == (photo != null);

  @override
  List<Object?> get props => [localId, body, photo, createdAt, failed];
}

/// [seq] makes each one distinct, so the same notice twice still fires.
sealed class OrderChatNotice extends Equatable {
  final int seq;

  const OrderChatNotice(this.seq);
}

final class OrderChatActionFailed extends OrderChatNotice {
  final Failure failure;

  const OrderChatActionFailed(super.seq, this.failure);

  @override
  List<Object?> get props => [seq, failure];
}

final class OrderChatPhotoRejected extends OrderChatNotice {
  final PhotoIssue issue;

  const OrderChatPhotoRejected(super.seq, this.issue);

  @override
  List<Object?> get props => [seq, issue];
}
