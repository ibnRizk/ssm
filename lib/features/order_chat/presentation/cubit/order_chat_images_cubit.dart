import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/repos/order_chat_repository.dart';

/// Screen-scoped: the photos of the chat's messages, each fetched with the
/// customer's token once its bubble first shows, and kept while the chat is
/// open.
class OrderChatImagesCubit extends Cubit<OrderChatImagesState> {
  final int orderId;
  final OrderChatRepository repository;

  OrderChatImagesCubit({required this.orderId, required this.repository})
    : super(const OrderChatImagesState());

  /// Does nothing for a photo that's loading or loaded; retries a failed
  /// one.
  Future<void> load(int messageId) async {
    if (state.of(messageId) case ChatImageLoading() || ChatImageReady()) return;
    emit(state.having(messageId, const ChatImageLoading()));
    final Either<Failure, Uint8List> result = await repository.getImage(
      orderId,
      messageId,
    );
    if (isClosed) return;
    emit(
      state.having(
        messageId,
        result.fold((_) => const ChatImageFailed(), ChatImageReady.new),
      ),
    );
  }
}

class OrderChatImagesState extends Equatable {
  final Map<int, ChatImage> _images;

  const OrderChatImagesState([this._images = const <int, ChatImage>{}]);

  /// Null until asked for.
  ChatImage? of(int messageId) => _images[messageId];

  OrderChatImagesState having(int messageId, ChatImage image) =>
      OrderChatImagesState(<int, ChatImage>{..._images, messageId: image});

  @override
  List<Object?> get props => [_images];
}

sealed class ChatImage {
  const ChatImage();
}

final class ChatImageLoading extends ChatImage {
  const ChatImageLoading();
}

final class ChatImageReady extends ChatImage {
  final Uint8List bytes;

  const ChatImageReady(this.bytes);
}

final class ChatImageFailed extends ChatImage {
  const ChatImageFailed();
}
