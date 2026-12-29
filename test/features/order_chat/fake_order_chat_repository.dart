import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/order_chat/domain/entities/order_message.dart';
import 'package:ssm/features/order_chat/domain/repos/order_chat_repository.dart';

OrderMessage chatMessage(
  int id, {
  bool mine = false,
  String? body,
  bool hasImage = false,
  DateTime? readAt,
  DateTime? createdAt,
}) => OrderMessage(
  id: id,
  orderId: 9,
  isMine: mine,
  body: body ?? 'm$id',
  hasImage: hasImage,
  readAt: readAt,
  createdAt: createdAt,
);

/// A small server: [stored] is the whole conversation, paged like the real
/// one. Sends wait for the test to answer them.
class FakeOrderChatRepository implements OrderChatRepository {
  List<OrderMessage> stored = <OrderMessage>[];
  bool canSend = true;
  Failure? readFailure;

  /// `(beforeId, afterId)` of each read.
  final List<(int?, int?)> reads = <(int?, int?)>[];

  final List<(String?, PickedPhoto?)> sent = <(String?, PickedPhoto?)>[];
  final List<Completer<Either<Failure, OrderMessage>>> sends =
      <Completer<Either<Failure, OrderMessage>>>[];

  Either<Failure, PickedPhoto?> pick = const Right<Failure, PickedPhoto?>(null);
  Either<Failure, Uint8List> image = Right<Failure, Uint8List>(Uint8List(1));
  int imageCalls = 0;

  @override
  Future<Either<Failure, OrderChatPage>> getMessages(
    int orderId, {
    int? beforeId,
    int? afterId,
  }) async {
    reads.add((beforeId, afterId));
    if (readFailure case final Failure failure) return Left(failure);
    const int size = OrderChatRepository.pageSize;
    final List<OrderMessage> page;
    if (afterId != null) {
      page = stored
          .where((OrderMessage m) => m.id > afterId)
          .take(size)
          .toList();
    } else {
      final List<OrderMessage> until = stored
          .where((OrderMessage m) => beforeId == null || m.id < beforeId)
          .toList();
      page = until.sublist(until.length > size ? until.length - size : 0);
    }
    return Right(
      OrderChatPage(canSend: canSend, otherPartyName: 'Mazaq', messages: page),
    );
  }

  @override
  Future<Either<Failure, OrderMessage>> send(
    int orderId, {
    String? body,
    PickedPhoto? photo,
  }) {
    sent.add((body, photo));
    final Completer<Either<Failure, OrderMessage>> call =
        Completer<Either<Failure, OrderMessage>>();
    sends.add(call);
    return call.future;
  }

  @override
  Future<Either<Failure, Uint8List>> getImage(
    int orderId,
    int messageId,
  ) async {
    imageCalls++;
    return image;
  }

  @override
  Future<Either<Failure, PickedPhoto?>> pickPhoto(PhotoSource source) async =>
      pick;
}
