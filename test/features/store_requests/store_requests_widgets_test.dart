import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ssm/config/routes/app_routes.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/localized_text.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_request_state.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_requests_list_cubit.dart';
import 'package:ssm/features/store_requests/presentation/screens/store_request_screen.dart';
import 'package:ssm/features/store_requests/presentation/screens/store_requests_screen.dart';
import 'package:ssm/features/store_requests/presentation/utils/store_request_labels.dart';
import 'package:ssm/features/store_requests/presentation/widgets/store_quote_card.dart';
import 'package:ssm/features/store_requests/presentation/widgets/store_request_card.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/fake_store_requests_repository.dart';
import '../../helpers/test_strings.dart';

Future<void> _pumpApp(WidgetTester tester, Widget home) async {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: appTheme,
        home: Scaffold(body: home),
      ),
    ),
  );
}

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

  group('StoreRequestCard', () {
    testWidgets('shows the store, the server status label and the total', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await _pumpApp(
        tester,
        StoreRequestCard(
          request: const StoreRequestDetails(
            id: 7,
            status: StoreRequestStatus.quoted,
            statusLabel: LocalizedText.translated(<String, String>{
              'ar': 'تم التسعير',
              'en': 'Priced',
            }),
            storeName: 'Tamimi',
            requestText: '2 milk, 1 bread',
            totalAmount: 90,
          ),
          onTap: () => taps++,
        ),
      );

      expect(find.text('Tamimi'), findsOneWidget);
      expect(find.text('Priced'), findsOneWidget);
      expect(find.text('2 milk, 1 bread'), findsOneWidget);
      expect(find.textContaining('90'), findsOneWidget);

      await tester.tap(find.text('Tamimi'));
      expect(taps, 1);
    });

    testWidgets('without a total or label: the app status, no amount', (
      WidgetTester tester,
    ) async {
      await _pumpApp(
        tester,
        StoreRequestCard(
          request: const StoreRequestDetails(
            id: 9,
            status: StoreRequestStatus.pending,
            storeName: 'Tamimi',
          ),
          onTap: () {},
        ),
      );

      expect(find.text(Strings.storeRequestStatusPending), findsOneWidget);
      expect(find.textContaining('SAR'), findsNothing);
      expect(find.textContaining(RegExp(r'\d+\.\d\d')), findsNothing);
    });

    testWidgets('every status has a label', (WidgetTester tester) async {
      for (final StoreRequestStatus status in StoreRequestStatus.values) {
        await _pumpApp(
          tester,
          StoreRequestCard(
            request: StoreRequestDetails(id: 1, status: status),
            onTap: () {},
          ),
        );
        expect(find.text(status.label), findsOneWidget, reason: '$status');
        expect(status.label, isNot(contains('not found')));
      }
    });
  });

  group('StoreQuoteCard', () {
    testWidgets('shows summary, note, items, delivery, total and expiry', (
      WidgetTester tester,
    ) async {
      await _pumpApp(
        tester,
        StoreQuoteCard(
          request: StoreRequestDetails(
            id: 9,
            status: StoreRequestStatus.quoted,
            quoteSummary: '2 milk, 1 bread',
            merchantNote: 'Fresh bread only after 5pm',
            itemsAmount: 80,
            deliveryFee: 10,
            totalAmount: 90,
            quoteExpiresAt: DateTime(2026, 12, 14, 18),
          ),
        ),
      );

      expect(find.text('2 milk, 1 bread'), findsOneWidget);
      expect(find.text('Fresh bread only after 5pm'), findsOneWidget);
      expect(find.text(Strings.storeRequestItemsLabel), findsOneWidget);
      expect(find.textContaining('80'), findsOneWidget);
      expect(find.textContaining('10'), findsWidgets);
      expect(find.textContaining('90'), findsOneWidget);
      expect(
        find.textContaining(Strings.storeRequestExpires('').trim()),
        findsOneWidget,
      );
    });
  });

  group('RejectQuoteDialog', () {
    /// Opens the dialog; the returned getter reads what it popped.
    Future<({String reason})? Function()> open(WidgetTester tester) async {
      ({String reason})? answer;
      await _pumpApp(
        tester,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async => answer = await showDialog<({String reason})>(
              context: context,
              builder: (_) => const RejectQuoteDialog(),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => answer;
    }

    testWidgets('confirming returns the trimmed reason', (
      WidgetTester tester,
    ) async {
      final ({String reason})? Function() answer = await open(tester);

      await tester.enterText(find.byType(TextField), '  Too expensive ');
      await tester.tap(find.text(Strings.storeRequestReject));
      await tester.pumpAndSettle();

      expect(answer(), (reason: 'Too expensive'));
    });

    testWidgets('confirming without a reason returns a blank one', (
      WidgetTester tester,
    ) async {
      final ({String reason})? Function() answer = await open(tester);

      await tester.tap(find.text(Strings.storeRequestReject));
      await tester.pumpAndSettle();

      expect(answer(), (reason: ''));
    });

    testWidgets('dismissing returns nothing', (WidgetTester tester) async {
      final ({String reason})? Function() answer = await open(tester);

      await tester.tap(find.text(Strings.cancel));
      await tester.pumpAndSettle();

      expect(find.byType(RejectQuoteDialog), findsNothing);
      expect(answer(), isNull);
    });
  });

  group('StoreRequestActionRefused.message', () {
    test('an unavailable (expired) quote says so', () {
      const StoreRequestActionRefused refused = StoreRequestActionRefused(
        1,
        ServerFailure(code: 'store_request_quote_not_actionable'),
        outdated: true,
        quoteUnavailable: true,
      );

      expect(refused.message, Strings.storeRequestQuoteUnavailable);
      expect(refused.message, isNot(contains('not found')));
    });

    test('another outdated answer says the request moved on', () {
      const StoreRequestActionRefused refused = StoreRequestActionRefused(
        1,
        ServerFailure(code: 'store_request_not_cancellable'),
        outdated: true,
      );

      expect(refused.message, Strings.storeRequestOutdated);
    });
  });

  group('StoreRequestsScreen', () {
    late FakeStoreRequestsRepository repository;

    setUp(() => repository = FakeStoreRequestsRepository());

    Future<void> pumpScreen(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1170, 2532)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final GoRouter router = GoRouter(
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (_, _) => BlocProvider<StoreRequestsListCubit>(
              create: (_) =>
                  StoreRequestsListCubit(repository: repository)..load(),
              child: const StoreRequestsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.storeRequest,
            builder: (_, GoRouterState state) =>
                Text('details ${state.pathParameters['requestId']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) =>
              MaterialApp.router(theme: appTheme, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('lists the requests; a tap opens the details', (
      WidgetTester tester,
    ) async {
      repository.pages[1] = const Right<Failure, StoreRequestsPage>(
        StoreRequestsPage(
          requests: <StoreRequestDetails>[
            StoreRequestDetails(
              id: 9,
              status: StoreRequestStatus.pending,
              storeName: 'Tamimi',
            ),
            StoreRequestDetails(
              id: 7,
              status: StoreRequestStatus.quoted,
              storeName: 'Danube',
              totalAmount: 90,
            ),
          ],
          totalSize: 2,
        ),
      );

      await pumpScreen(tester);

      expect(find.text(Strings.storeRequestsTitle), findsOneWidget);
      expect(find.text('Tamimi'), findsOneWidget);
      expect(find.text('Danube'), findsOneWidget);
      expect(find.text(Strings.storeRequestStatusQuoted), findsOneWidget);

      await tester.tap(find.text('Danube'));
      await tester.pumpAndSettle();

      expect(find.text('details 7'), findsOneWidget);
    });

    testWidgets('an empty list says so', (WidgetTester tester) async {
      await pumpScreen(tester);

      expect(find.text(Strings.storeRequestsEmpty), findsOneWidget);
    });

    testWidgets('a failed load offers a retry that reloads', (
      WidgetTester tester,
    ) async {
      repository.pages[1] = const Left<Failure, StoreRequestsPage>(
        NetworkFailure(),
      );
      await pumpScreen(tester);
      expect(find.text('Tamimi'), findsNothing);

      repository.pages[1] = const Right<Failure, StoreRequestsPage>(
        StoreRequestsPage(
          requests: <StoreRequestDetails>[
            StoreRequestDetails(
              id: 9,
              status: StoreRequestStatus.pending,
              storeName: 'Tamimi',
            ),
          ],
          totalSize: 1,
        ),
      );
      await tester.tap(find.text(Strings.retry));
      await tester.pumpAndSettle();

      expect(find.text('Tamimi'), findsOneWidget);
      expect(repository.pagesAsked, <int>[1, 1]);
    });
  });
}
