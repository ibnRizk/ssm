import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ssm/config/routes/app_routes.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request.dart';
import 'package:ssm/features/pharmacy/presentation/widgets/pharmacy_sent_dialog.dart';

import '../../helpers/test_strings.dart';

const PharmacyRequestReceipt _receipt = PharmacyRequestReceipt(
  id: 13,
  warning: 'Prices may change with availability.',
);

void main() {
  setUpAll(installEnglishStrings);
  tearDownAll(removeTestStrings);

  /// Home, the pharmacy form pushed over it (as the home tile does), and
  /// the request detail route — the same paths as the app's.
  Future<GoRouter> pumpForm(WidgetTester tester) async {
    final GoRouter router = GoRouter(
      initialLocation: '/home',
      routes: <RouteBase>[
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: AppRoutes.pharmacyOrder,
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => confirmPharmacyRequestSent(context, _receipt),
                child: const Text('send'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.pharmacyRequest,
          builder: (_, GoRouterState state) => Scaffold(
            body: Text('request ${state.pathParameters['requestId']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push(AppRoutes.pharmacyOrder);
    await tester.pumpAndSettle();
    await tester.tap(find.text('send'));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('the dialog shows the disclaimer and both choices', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);

    expect(find.text(Strings.pharmacySentTitle), findsOneWidget);
    expect(find.text(_receipt.warning!), findsOneWidget);
    expect(find.text(Strings.pharmacySentViewRequest), findsOneWidget);
    expect(find.text(Strings.ok), findsOneWidget);
  });

  testWidgets('"View request" opens the new request by its id', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);

    await tester.tap(find.text(Strings.pharmacySentViewRequest));
    await tester.pumpAndSettle();

    expect(find.text('request 13'), findsOneWidget);
    expect(find.text('send'), findsNothing);
  });

  testWidgets('Back from the request skips the already-sent form', (
    WidgetTester tester,
  ) async {
    final GoRouter router = await pumpForm(tester);
    await tester.tap(find.text(Strings.pharmacySentViewRequest));
    await tester.pumpAndSettle();

    router.pop();
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.text('send'), findsNothing);
  });

  testWidgets('"OK" closes the form without opening the request', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);

    await tester.tap(find.text(Strings.ok));
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.textContaining('request'), findsNothing);
  });
}
