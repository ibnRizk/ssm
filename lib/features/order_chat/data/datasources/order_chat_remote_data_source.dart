import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../../core/api/api_endpoints.dart';
import '../../../../core/api/dio_consumer.dart';
import '../../../../core/media/picked_photo.dart';
import '../../domain/entities/order_message.dart';
import '../models/order_chat_models.dart';

abstract class OrderChatRemoteDataSource {
  Future<OrderChatPage> getMessages(
    int orderId, {
    required int limit,
    int? beforeId,
    int? afterId,
  });

  Future<OrderMessage> send(int orderId, {String? body, PickedPhoto? photo});

  Future<Uint8List> getImage(int orderId, int messageId);
}

class OrderChatRemoteDataSourceImpl implements OrderChatRemoteDataSource {
  final DioConsumer consumer;

  const OrderChatRemoteDataSourceImpl({required this.consumer});

  /// Up to a 5 MB photo on a slow mobile link.
  static const Duration uploadTimeout = Duration(seconds: 60);

  @override
  Future<OrderChatPage> getMessages(
    int orderId, {
    required int limit,
    int? beforeId,
    int? afterId,
  }) async => OrderChatModels.pageFromJson(
    await consumer.get(
      ApiEndpoints.orderMessages(orderId),
      queryParameters: <String, dynamic>{
        'limit': limit,
        'before_id': ?beforeId,
        'after_id': ?afterId,
      },
    ),
  );

  @override
  Future<OrderMessage> send(
    int orderId, {
    String? body,
    PickedPhoto? photo,
  }) async {
    final FormData form = FormData();
    if (body != null) form.fields.add(MapEntry<String, String>('body', body));
    if (photo != null) {
      form.files.add(
        MapEntry<String, MultipartFile>(
          'image',
          await MultipartFile.fromFile(
            photo.path,
            filename: photo.fileName,
            contentType: DioMediaType('image', photo.mimeSubtype),
          ),
        ),
      );
    }
    return OrderChatModels.sentFromJson(
      await consumer.post(
        ApiEndpoints.orderMessages(orderId),
        formData: form,
        sendTimeout: uploadTimeout,
      ),
    );
  }

  @override
  Future<Uint8List> getImage(int orderId, int messageId) =>
      consumer.getBytes(ApiEndpoints.orderMessageImage(orderId, messageId));
}
