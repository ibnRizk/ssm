import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/core/push/notification_target.dart';
import 'package:ssm/core/push/push_payload.dart';
import 'package:ssm/core/realtime/realtime_event.dart';
import 'package:ssm/features/order_chat/domain/entities/order_message.dart';
import 'package:ssm/features/order_chat/domain/repos/order_chat_repository.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_cubit.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_images_cubit.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_state.dart';

import '../../helpers/fake_push_repository.dart';
import '../../helpers/fake_realtime_repository.dart';
import 'fake_order_chat_repository.dart';

const PickedPhoto _photo = PickedPhoto(
  path: '/tmp/a.jpg',
  fileName: 'a.jpg',
  sizeBytes: 10,
);

class _FakeTimer implements Timer {
  final void Function(Timer) onTick;
  bool cancelled = false;

  _FakeTimer(this.onTick);

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;
}

void main() {
  late FakeOrderChatRepository repository;
  late FakeRealtimeRepository realtime;
  late FakePushRepository push;
  late List<_FakeTimer> timers;
  late OrderChatCubit cubit;

  setUp(() {
    repository = FakeOrderChatRepository();
    realtime = FakeRealtimeRepository();
    push = FakePushRepository();
    timers = <_FakeTimer>[];
    cubit = OrderChatCubit(
      orderId: 9,
      repository: repository,
      realtime: realtime,
      push: push,
      periodicTimer: (_, void Function(Timer) onTick) {
        final _FakeTimer timer = _FakeTimer(onTick);
        timers.add(timer);
        return timer;
      },
      now: () => DateTime(2026, 12, 30),
    );
  });

  tearDown(() => cubit.close());

  OrderChatLoaded loaded() => cubit.state as OrderChatLoaded;
  List<int> ids() => <int>[
    for (final OrderMessage m in loaded().messages) m.id,
  ];
  void store(int from, int to) => repository.stored = <OrderMessage>[
    for (int id = from; id <= to; id++) chatMessage(id),
  ];

  group('reading', () {
    test('loads the latest messages and whether the chat is open', () async {
      store(1, 3);

      await cubit.load();

      expect(ids(), <int>[1, 2, 3]);
      expect(loaded().canSend, isTrue);
      expect(loaded().storeName, 'Mazaq');
      expect(loaded().hasOlder, isFalse);
    });

    test("someone else's order is an error", () async {
      repository.readFailure = const NotFoundFailure();

      await cubit.load();

      expect(cubit.state, const OrderChatError(NotFoundFailure()));
    });

    test('older messages load before the first shown', () async {
      store(1, 80);
      await cubit.load();
      expect(ids().first, 31);

      await cubit.loadOlder();

      expect(ids(), <int>[for (int i = 1; i <= 80; i++) i]);
      expect(loaded().hasOlder, isFalse);
    });

    test('a new message event reads it', () async {
      store(1, 1);
      await cubit.load();
      store(1, 2);

      realtime.emit(const OrderMessageCreated(9, fromCustomer: false));
      await pumpEventQueue();

      expect(ids(), <int>[1, 2]);
    });

    test("another order's message is ignored", () async {
      await cubit.load();

      realtime.emit(const OrderMessageCreated(10, fromCustomer: false));
      await pumpEventQueue();

      expect(repository.reads, hasLength(1));
    });

    test('a push about this chat reads it too', () async {
      await cubit.load();

      push.foreground.add(
        const PushPayload(
          type: 'ssm.order.message',
          entityType: 'order',
          entityId: '9',
        ),
      );
      await pumpEventQueue();

      expect(repository.reads, hasLength(2));
    });

    test('a reconnect after a long drop leaves no hole', () async {
      store(1, 5);
      await cubit.load();
      store(1, 130);

      realtime.emit(const RealtimeReconnected());
      await pumpEventQueue();

      expect(ids(), <int>[for (int i = 1; i <= 130; i++) i]);
    });

    test('a sync picks up the read mark on a sent message', () async {
      repository.stored = <OrderMessage>[chatMessage(1, mine: true)];
      await cubit.load();
      final DateTime readAt = DateTime(2026, 12, 30, 10);
      repository.stored = <OrderMessage>[
        chatMessage(1, mine: true, readAt: readAt),
      ];

      await cubit.sync();

      expect(loaded().messages.single.readAt, readAt);
    });

    test('a failed sync keeps the conversation', () async {
      store(1, 2);
      await cubit.load();
      repository.readFailure = const NetworkFailure();

      await cubit.sync();

      expect(ids(), <int>[1, 2]);
    });

    test('the order being delivered closes the chat', () async {
      await cubit.load();
      repository.canSend = false;

      realtime.emit(const OrderStatusChanged(9));
      await pumpEventQueue();

      expect(loaded().canSend, isFalse);
    });
  });

  group('polling', () {
    test('reads while the socket is down', () async {
      await cubit.load();

      timers.single.onTick(timers.single);
      await pumpEventQueue();

      expect(repository.reads, hasLength(2));
    });

    test('rests while the socket is up', () async {
      realtime.connected = true;
      await cubit.load();

      timers.single.onTick(timers.single);
      await pumpEventQueue();

      expect(repository.reads, hasLength(1));
    });

    test('stops in the background and catches up on return', () async {
      await cubit.load();

      cubit.pause();
      expect(timers.single.cancelled, isTrue);
      await cubit.resume();

      expect(repository.reads, hasLength(2));
      expect(timers, hasLength(2));
    });
  });

  group('sending', () {
    test('shows the message at once, then as stored', () async {
      await cubit.load();

      expect(cubit.send('  hi '), isTrue);
      expect(loaded().outgoing.single.body, 'hi');
      repository.sends.single.complete(
        Right(chatMessage(7, mine: true, body: 'hi')),
      );
      await pumpEventQueue();

      expect(loaded().outgoing, isEmpty);
      expect(ids(), <int>[7]);
    });

    test('blank text without a photo sends nothing', () async {
      await cubit.load();

      expect(cubit.send('  '), isFalse);
      expect(repository.sent, isEmpty);
    });

    test('messages go out one at a time, in order', () async {
      await cubit.load();
      cubit
        ..send('a')
        ..send('b');
      expect(repository.sent, hasLength(1));

      repository.sends.first.complete(
        Right(chatMessage(1, mine: true, body: 'a')),
      );
      await pumpEventQueue();

      expect(repository.sent.last.$1, 'b');
    });

    test('a message read back before its answer shows once', () async {
      await cubit.load();
      cubit.send('hi');
      repository.stored = <OrderMessage>[
        chatMessage(7, mine: true, body: 'hi'),
      ];
      await cubit.sync();

      repository.sends.single.complete(
        Right(chatMessage(7, mine: true, body: 'hi')),
      );
      await pumpEventQueue();

      expect(ids(), <int>[7]);
      expect(loaded().outgoing, isEmpty);
    });

    test('a failed message stays, to retry', () async {
      await cubit.load();
      cubit.send('hi');
      repository.sends.single.complete(const Left(NetworkFailure()));
      await pumpEventQueue();
      expect(loaded().outgoing.single.failed, isTrue);
      expect(loaded().notice, isA<OrderChatActionFailed>());

      unawaited(cubit.retry(loaded().outgoing.single.localId));
      await pumpEventQueue();

      expect(repository.sent, hasLength(2));
    });

    test('a retry does not repeat a message that arrived after all', () async {
      await cubit.load();
      cubit.send('hi');
      repository.sends.single.complete(const Left(NetworkFailure()));
      await pumpEventQueue();
      repository.stored = <OrderMessage>[
        chatMessage(7, mine: true, body: 'hi'),
      ];

      await cubit.retry(1);

      expect(repository.sent, hasLength(1));
      expect(loaded().outgoing, isEmpty);
      expect(ids(), <int>[7]);
    });

    test('a failed message can be deleted', () async {
      await cubit.load();
      cubit.send('hi');
      repository.sends.single.complete(const Left(NetworkFailure()));
      await pumpEventQueue();

      cubit.discard(1);

      expect(loaded().isEmpty, isTrue);
    });

    test('chat_closed locks the chat', () async {
      await cubit.load();
      cubit.send('hi');

      repository.sends.single.complete(
        const Left(ConflictFailure(code: orderChatClosedCode)),
      );
      await pumpEventQueue();

      expect(loaded().canSend, isFalse);
      expect(cubit.send('again'), isFalse);
    });
  });

  group('photos', () {
    test('a photo goes with the next message, and shows from here', () async {
      repository.pick = const Right<Failure, PickedPhoto?>(_photo);
      await cubit.load();
      await cubit.pickPhoto(PhotoSource.gallery);
      expect(loaded().attachment, _photo);

      cubit.send('');
      expect(loaded().attachment, isNull);
      expect(repository.sent.single, (null, _photo));
      repository.sends.single.complete(
        Right(chatMessage(7, mine: true, hasImage: true)),
      );
      await pumpEventQueue();

      expect(loaded().localPhotos, <int, String>{7: '/tmp/a.jpg'});
    });

    test('one over 5 MB is refused before sending', () async {
      repository.pick = const Right<Failure, PickedPhoto?>(
        PickedPhoto(
          path: '/tmp/a.jpg',
          fileName: 'a.jpg',
          sizeBytes: OrderMessage.maxPhotoBytes + 1,
        ),
      );
      await cubit.load();

      await cubit.pickPhoto(PhotoSource.camera);

      expect(loaded().attachment, isNull);
      expect(
        loaded().notice,
        const OrderChatPhotoRejected(1, PhotoIssue.tooLarge),
      );
    });

    test('a stored photo is fetched once, and again after a failure', () async {
      final OrderChatImagesCubit images = OrderChatImagesCubit(
        orderId: 9,
        repository: repository,
      );
      addTearDown(images.close);
      repository.image = const Left(NetworkFailure());
      await images.load(1);
      expect(images.state.of(1), isA<ChatImageFailed>());

      repository.image = (FakeOrderChatRepository()).image;
      await images.load(1);
      await images.load(1);

      expect(images.state.of(1), isA<ChatImageReady>());
      expect(repository.imageCalls, 2);
    });
  });

  test('banners for this chat are silenced while it is open', () async {
    expect(push.silenced, contains(const OrderChatTarget(9)));

    await cubit.close();

    expect(push.silenced, isEmpty);
  });
}
