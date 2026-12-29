import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/push/push_payload.dart';
import 'package:ssm/core/realtime/realtime_event.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_unread_cubit.dart';

import '../../helpers/fake_push_repository.dart';
import '../../helpers/fake_realtime_repository.dart';

void main() {
  late FakeRealtimeRepository realtime;
  late FakePushRepository push;
  late StreamController<void> signedOut;
  late OrderChatUnreadCubit cubit;

  const OrderMessageCreated fromStore = OrderMessageCreated(
    9,
    fromCustomer: false,
  );
  const PushPayload messagePush = PushPayload(
    type: 'ssm.order.message',
    entityType: 'order',
    entityId: '9',
  );

  setUp(() {
    realtime = FakeRealtimeRepository();
    push = FakePushRepository();
    signedOut = StreamController<void>(sync: true);
    cubit = OrderChatUnreadCubit(
      realtime: realtime,
      push: push,
      signedOut: signedOut.stream,
    );
  });

  tearDown(() async {
    await cubit.close();
    await signedOut.close();
  });

  test("counts the store's messages per order", () {
    realtime
      ..emit(fromStore)
      ..emit(fromStore);

    expect(cubit.state.of(9), 2);
    expect(cubit.state.of(10), 0);
  });

  test("the customer's own message is not unread", () {
    realtime.emit(const OrderMessageCreated(9, fromCustomer: true));

    expect(cubit.state.of(9), 0);
  });

  test('a push counts while the socket is down', () {
    push.foreground.add(messagePush);

    expect(cubit.state.of(9), 1);
  });

  test('a push does not count twice while the socket is up', () {
    realtime
      ..connected = true
      ..emit(fromStore);
    push.foreground.add(messagePush);

    expect(cubit.state.of(9), 1);
  });

  test('opening the chat clears the count and holds it at zero', () {
    realtime.emit(fromStore);
    cubit.opened(9);
    realtime.emit(fromStore);

    expect(cubit.state.of(9), 0);
  });

  test('counts again once the chat is closed', () {
    cubit
      ..opened(9)
      ..closed(9);
    realtime.emit(fromStore);

    expect(cubit.state.of(9), 1);
  });

  test('signing out forgets the counts', () {
    realtime.emit(fromStore);

    signedOut.add(null);

    expect(cubit.state.of(9), 0);
  });
}
