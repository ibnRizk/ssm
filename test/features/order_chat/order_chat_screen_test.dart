import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/order_chat/domain/entities/order_message.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_cubit.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_images_cubit.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_state.dart';
import 'package:ssm/features/order_chat/presentation/cubit/order_chat_unread_cubit.dart';
import 'package:ssm/features/order_chat/presentation/screens/order_chat_screen.dart';
import 'package:ssm/features/order_chat/presentation/utils/chat_entries.dart';
import 'package:ssm/features/order_chat/presentation/utils/order_chat_labels.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/fake_push_repository.dart';
import '../../helpers/fake_realtime_repository.dart';
import '../../helpers/test_strings.dart';
import 'fake_order_chat_repository.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    installEnglishStrings();
    if (!ServiceLocator.instance.isRegistered<AppColors>()) {
      ServiceLocator.injectAppColors(AppColors.light);
    }
  });
  tearDownAll(() {
    removeTestStrings();
    ServiceLocator.instance.unregister<AppColors>();
  });

  Future<void> pump(
    WidgetTester tester,
    FakeOrderChatRepository repository,
  ) async {
    final FakeRealtimeRepository realtime = FakeRealtimeRepository();
    final FakePushRepository push = FakePushRepository();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MultiBlocProvider(
          providers: <BlocProvider<dynamic>>[
            BlocProvider<OrderChatUnreadCubit>(
              create: (_) => OrderChatUnreadCubit(
                realtime: realtime,
                push: push,
                signedOut: const Stream<void>.empty(),
              ),
            ),
            BlocProvider<OrderChatCubit>(
              create: (_) => OrderChatCubit(
                orderId: 9,
                repository: repository,
                realtime: realtime,
                push: push,
              )..load(),
            ),
            BlocProvider<OrderChatImagesCubit>(
              create: (_) =>
                  OrderChatImagesCubit(orderId: 9, repository: repository),
            ),
          ],
          child: MaterialApp(theme: appTheme, home: const OrderChatScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sending clears the field and shows the message', (
    WidgetTester tester,
  ) async {
    final FakeOrderChatRepository repository = FakeOrderChatRepository();
    await pump(tester, repository);

    await tester.enterText(find.byType(TextField), 'hello there');
    await tester.pump();
    await tester.tap(find.byTooltip(Strings.orderChatSend));
    await tester.pumpAndSettle();

    expect(repository.sent.single.$1, 'hello there');
    expect(find.text('hello there'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('a closed chat shows its messages and no input', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      FakeOrderChatRepository()
        ..canSend = false
        ..stored = <OrderMessage>[chatMessage(1, body: 'On its way')],
    );

    expect(find.text('On its way'), findsOneWidget);
    expect(find.text(Strings.orderChatClosedTitle), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a starter lands in the field, not sent yet', (
    WidgetTester tester,
  ) async {
    final FakeOrderChatRepository repository = FakeOrderChatRepository();
    await pump(tester, repository);

    await tester.tap(find.text(Strings.orderChatStarterReady));
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      Strings.orderChatStarterReady,
    );
    expect(repository.sent, isEmpty);
  });

  group('chatEntries', () {
    test('comes newest first, outgoing after stored', () {
      final List<ChatEntry> entries = chatEntries(
        <OrderMessage>[chatMessage(1), chatMessage(2)],
        <OutgoingMessage>[
          OutgoingMessage(localId: 1, createdAt: DateTime(2026), body: 'x'),
        ],
      );

      expect(entries.first, isA<OutgoingEntry>());
      expect((entries.last as StoredEntry).message.id, 1);
    });

    test('marks where a day starts and a run ends', () {
      final List<ChatEntry> entries = chatEntries(<OrderMessage>[
        chatMessage(1, createdAt: DateTime(2026, 12, 29, 9)),
        chatMessage(2, createdAt: DateTime(2026, 12, 29, 10)),
        chatMessage(3, mine: true, createdAt: DateTime(2026, 12, 30)),
      ], const <OutgoingMessage>[]).reversed.toList();

      expect(entries.map((ChatEntry e) => e.startsDay), <bool>[
        true,
        false,
        true,
      ]);
      expect(entries.map((ChatEntry e) => e.endsRun), <bool>[
        false,
        true,
        true,
      ]);
    });
  });

  test('Arabic times keep the digits the app uses', () async {
    await initializeDateFormatting('ar');

    expect(
      chatTimeLabel(DateTime(2026, 12, 30, 9, 41), languageCode: 'ar'),
      startsWith('9:41'),
    );
  });

  test('days read as today, yesterday, then a date', () {
    String label(DateTime day) =>
        chatDayLabel(day, now: DateTime(2026, 12, 30, 1), languageCode: 'en');

    expect(label(DateTime(2026, 12, 30)), Strings.orderChatToday);
    expect(label(DateTime(2026, 12, 29, 23)), Strings.orderChatYesterday);
    expect(label(DateTime(2026, 12, 5)), 'Dec 5');
  });
}
