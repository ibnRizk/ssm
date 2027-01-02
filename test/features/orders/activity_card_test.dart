import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/localized_text.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/orders/domain/entities/activity_item.dart';
import 'package:ssm/features/orders/domain/entities/order_list_entry.dart';
import 'package:ssm/features/orders/presentation/utils/activity_labels.dart';
import 'package:ssm/features/orders/presentation/widgets/activity_card.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/test_strings.dart';

void main() {
  setUpAll(() async {
    installEnglishStrings();
    await initializeDateFormatting('en');
    if (!ServiceLocator.instance.isRegistered<AppColors>()) {
      ServiceLocator.injectAppColors(AppColors.light);
    }
  });
  tearDownAll(() {
    removeTestStrings();
    ServiceLocator.instance.unregister<AppColors>();
  });

  group('ActivityItemLabels', () {
    test("the server's status label wins", () {
      const ActivityItem item = ActivityItem(
        kind: ActivityKind.parcel,
        id: 23,
        statusLabel: LocalizedText.translated(<String, String>{
          'ar': 'قيد التوصيل',
          'en': 'On its way',
        }),
      );
      expect(item.statusText, 'On its way');
    });

    test('an order still to be paid online says so, over the label', () {
      const ActivityItem item = ActivityItem(
        kind: ActivityKind.order,
        id: 1,
        statusLabel: LocalizedText.translated(<String, String>{
          'ar': 'قيد الانتظار',
          'en': 'Pending',
        }),
        order: OrderListEntry(
          id: 1,
          status: OrderListStatus.pending,
          awaitsPayment: true,
        ),
      );

      expect(item.statusText, Strings.paymentAwaitingTitle);
    });

    test('a store order without one uses its own status', () {
      final ActivityItem item = ActivityItem.fromOrder(
        const OrderListEntry(id: 1, status: OrderListStatus.delivered),
      );
      expect(item.statusText, Strings.ordersStatusDelivered);
      expect(item.tone, ActivityTone.done);
      expect(item.isCurrent, isFalse);
    });

    test('the tone reads the raw status', () {
      expect(
        const ActivityItem(
          kind: ActivityKind.parcel,
          status: 'FAILED_DELIVERY',
          isCurrent: true,
        ).tone,
        ActivityTone.problem,
      );
      expect(
        const ActivityItem(
          kind: ActivityKind.pharmacyRequest,
          status: 'quoted',
          isCurrent: true,
        ).tone,
        ActivityTone.active,
      );
      expect(
        const ActivityItem(
          kind: ActivityKind.c2cParcel,
          status: 'delivered',
        ).tone,
        ActivityTone.done,
      );
    });

    test('the meta line has one # before the reference', () {
      expect(
        const ActivityItem(
          kind: ActivityKind.parcel,
          reference: 'SSM-P22',
        ).metaLine(DateTime(2026, 11, 21), 'en'),
        '#SSM-P22',
      );
      expect(
        const ActivityItem(
          kind: ActivityKind.parcel,
          id: 22,
        ).metaLine(DateTime(2026, 11, 21), 'en'),
        '#22',
      );
    });

    test('the title falls back to the type', () {
      expect(
        const ActivityItem(kind: ActivityKind.pharmacyRequest).titleText,
        Strings.ordersKindPharmacy,
      );
    });
  });

  group('ActivityCard', () {
    Future<void> pump(WidgetTester tester, Widget card) async {
      tester.view
        ..physicalSize = const Size(1170, 2532)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, __) => MaterialApp(
            theme: appTheme,
            home: Scaffold(body: card),
          ),
        ),
      );
    }

    testWidgets('shows title, status, type, amount; the card taps through', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await pump(
        tester,
        ActivityCard(
          item: const ActivityItem(
            kind: ActivityKind.pharmacyRequest,
            id: 13,
            title: 'Al Dawaa',
            reference: '13',
            statusLabel: LocalizedText.plain('Priced'),
            amount: 123,
            itemsCount: 2,
            isCurrent: true,
          ),
          onTap: () => taps++,
        ),
      );

      expect(find.text('Al Dawaa'), findsOneWidget);
      expect(find.text('Priced'), findsOneWidget);
      expect(find.text(Strings.ordersKindPharmacy), findsOneWidget);
      expect(find.text(Strings.ordersItemsCount(2)), findsOneWidget);
      expect(find.textContaining('123'), findsOneWidget);
      expect(find.text(Strings.ordersReorderButton), findsNothing);

      await tester.tap(find.text('Al Dawaa'));
      expect(taps, 1);
    });

    testWidgets('a past store order also offers Reorder', (
      WidgetTester tester,
    ) async {
      int reorders = 0;
      await pump(
        tester,
        ActivityCard(
          item: ActivityItem.fromOrder(
            const OrderListEntry(
              id: 7,
              status: OrderListStatus.delivered,
              storeName: 'Mazaq',
            ),
          ),
          onTap: () {},
          onReorder: () => reorders++,
        ),
      );

      await tester.tap(find.text(Strings.ordersReorderButton));
      expect(reorders, 1);
    });

    testWidgets('a card without a status leaves the pill out', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        const ActivityCard(
          item: ActivityItem(kind: ActivityKind.parcel, title: 'Parcel 22'),
        ),
      );

      expect(find.text('Parcel 22'), findsOneWidget);
      // Only the type badge — no status pill.
      expect(find.text(Strings.ordersKindParcel), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
