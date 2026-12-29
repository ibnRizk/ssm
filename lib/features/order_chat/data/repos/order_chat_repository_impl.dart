import 'dart:typed_data';

import 'package:dartz/dartz.dart';

import '../../../../core/api/safe_api_call.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/media/photo_picker_data_source.dart';
import '../../../../core/media/picked_photo.dart';
import '../../domain/entities/order_message.dart';
import '../../domain/repos/order_chat_repository.dart';
import '../datasources/order_chat_remote_data_source.dart';

class OrderChatRepositoryImpl implements OrderChatRepository {
  final OrderChatRemoteDataSource remote;
  final PhotoPickerDataSource photoPicker;

  const OrderChatRepositoryImpl({
    required this.remote,
    required this.photoPicker,
  });

  @override
  Future<Either<Failure, OrderChatPage>> getMessages(
    int orderId, {
    int? beforeId,
    int? afterId,
  }) => safeApiCall(
    () => remote.getMessages(
      orderId,
      limit: OrderChatRepository.pageSize,
      beforeId: beforeId,
      afterId: afterId,
    ),
  );

  @override
  Future<Either<Failure, OrderMessage>> send(
    int orderId, {
    String? body,
    PickedPhoto? photo,
  }) => safeApiCall(() => remote.send(orderId, body: body, photo: photo));

  @override
  Future<Either<Failure, Uint8List>> getImage(int orderId, int messageId) =>
      safeApiCall(() => remote.getImage(orderId, messageId));

  @override
  Future<Either<Failure, PickedPhoto?>> pickPhoto(PhotoSource source) =>
      safeApiCall(
        () async => (await photoPicker.pick(source, limit: 1)).firstOrNull,
      );
}
