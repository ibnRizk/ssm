import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/media/picked_photo.dart';
import '../entities/order_message.dart';

/// The 409 code for writing to a chat that isn't open. Comes back as a
/// [ConflictFailure] whose `code` is this.
const String orderChatClosedCode = 'chat_closed';

abstract class OrderChatRepository {
  static const int pageSize = 50;

  /// The latest [pageSize] messages — or those right before [beforeId], or
  /// right after [afterId] — oldest first. Reading marks the store's
  /// messages as read. Someone else's order is a [NotFoundFailure].
  Future<Either<Failure, OrderChatPage>> getMessages(
    int orderId, {
    int? beforeId,
    int? afterId,
  });

  /// Sends [body], [photo], or both; the answer is the message as stored.
  Future<Either<Failure, OrderMessage>> send(
    int orderId, {
    String? body,
    PickedPhoto? photo,
  });

  /// A message's photo. Private: fetched with the customer's token.
  Future<Either<Failure, Uint8List>> getImage(int orderId, int messageId);

  /// Null when the customer cancelled.
  Future<Either<Failure, PickedPhoto?>> pickPhoto(PhotoSource source);
}
