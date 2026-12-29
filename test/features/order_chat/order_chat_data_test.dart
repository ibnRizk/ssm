import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/media/photo_picker_data_source.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/features/order_chat/data/datasources/order_chat_remote_data_source.dart';
import 'package:ssm/features/order_chat/data/models/order_chat_models.dart';
import 'package:ssm/features/order_chat/data/repos/order_chat_repository_impl.dart';
import 'package:ssm/features/order_chat/domain/entities/order_message.dart';
import 'package:ssm/features/order_chat/domain/repos/order_chat_repository.dart';

import '../../helpers/fake_dio_consumer.dart';

class _UnusedPicker implements PhotoPickerDataSource {
  @override
  Future<List<PickedPhoto>> pick(PhotoSource source, {required int limit}) =>
      throw UnimplementedError();
}

const Map<String, dynamic> _message = <String, dynamic>{
  'id': 5,
  'order_id': 9,
  'sender_type': 'merchant',
  'is_mine': false,
  'body': 'أهلاً',
  'image_url': '/api/v1/customer/orders/9/messages/5/image',
  'read_at': null,
  'created_at': '2026-12-28T10:00:00Z',
};

void main() {
  group('OrderChatModels', () {
    test('reads a page', () {
      final OrderChatPage page = OrderChatModels.pageFromJson(<String, dynamic>{
        'order_id': 9,
        'can_send': true,
        'other_party': <String, dynamic>{'type': 'store', 'name': 'Mazaq'},
        'messages': <dynamic>[_message],
      });

      expect(page.canSend, isTrue);
      expect(page.otherPartyName, 'Mazaq');
      expect(
        page.messages.single,
        OrderMessage(
          id: 5,
          orderId: 9,
          isMine: false,
          body: 'أهلاً',
          hasImage: true,
          createdAt: DateTime.utc(2026, 12, 28, 10).toLocal(),
        ),
      );
    });

    test('a missing can_send reads as closed', () {
      expect(
        OrderChatModels.pageFromJson(<String, dynamic>{
          'messages': <dynamic>[],
        }).canSend,
        isFalse,
      );
    });

    test('an unusable message is skipped', () {
      expect(
        OrderChatModels.pageFromJson(<String, dynamic>{
          'messages': <dynamic>[
            <String, dynamic>{'body': 'x'},
            _message,
          ],
        }).messages,
        hasLength(1),
      );
    });

    test('throws ServerException without messages', () {
      expect(
        () => OrderChatModels.pageFromJson(<String, dynamic>{}),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('OrderChatRepositoryImpl', () {
    late FakeDioConsumer consumer;
    late OrderChatRepositoryImpl repository;

    setUp(() {
      consumer = FakeDioConsumer();
      repository = OrderChatRepositoryImpl(
        remote: OrderChatRemoteDataSourceImpl(consumer: consumer),
        photoPicker: _UnusedPicker(),
      );
    });

    test('reads after an id', () async {
      consumer.response = <String, dynamic>{'messages': <dynamic>[]};

      await repository.getMessages(9, afterId: 5);

      expect(consumer.lastPath, '/api/v1/customer/orders/9/messages');
      expect(consumer.lastQuery, <String, dynamic>{'limit': 50, 'after_id': 5});
    });

    test('sends text and photo as multipart', () async {
      final Directory dir = await Directory.systemTemp.createTemp('chat');
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/a.jpg')..writeAsBytesSync(<int>[1]);
      consumer.response = <String, dynamic>{'message': _message};

      final Either<Failure, OrderMessage> result = await repository.send(
        9,
        body: 'hi',
        photo: PickedPhoto(path: file.path, fileName: 'a.jpg', sizeBytes: 1),
      );

      expect(result.isRight(), isTrue);
      expect(consumer.lastVerb, 'POST');
      expect(consumer.lastFormData!.fields.single.value, 'hi');
      expect(consumer.lastFormData!.files.single.key, 'image');
    });

    test('a photo alone goes without a body', () async {
      final Directory dir = await Directory.systemTemp.createTemp('chat');
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/a.jpg')..writeAsBytesSync(<int>[1]);
      consumer.response = <String, dynamic>{'message': _message};

      await repository.send(
        9,
        photo: PickedPhoto(path: file.path, fileName: 'a.jpg', sizeBytes: 1),
      );

      expect(consumer.lastFormData!.fields, isEmpty);
    });

    test('a closed chat keeps its code', () async {
      consumer.error = const ConflictException(code: orderChatClosedCode);

      final Either<Failure, OrderMessage> result = await repository.send(
        9,
        body: 'hi',
      );

      expect(result, const Left(ConflictFailure(code: orderChatClosedCode)));
    });

    test('the photo is fetched as bytes', () async {
      await repository.getImage(9, 5);

      expect(consumer.lastVerb, 'GET_BYTES');
      expect(consumer.lastPath, '/api/v1/customer/orders/9/messages/5/image');
    });
  });

  test('the chat never goes out with guest credentials', () {
    expect(ApiEndpoints.isGuestScoped(ApiEndpoints.orderMessages(9)), isFalse);
    expect(
      ApiEndpoints.isGuestScoped('/api/v1/customer/orders/9/tracking'),
      isTrue,
    );
  });
}
