import 'package:dartz/dartz.dart' show Right;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ssm/config/routes/app_routes.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_availability_cubit.dart';
import 'package:ssm/injection_container.dart';

import 'fake_payments_repository.dart';
import 'test_strings.dart';

/// `setUpAll` / `tearDownAll` for screens that read `Strings` and colors.
void installScreenDependencies() {
  setUpAll(() {
    installEnglishStrings();
    if (!ServiceLocator.instance.isRegistered<AppColors>()) {
      ServiceLocator.injectAppColors(AppColors.light);
    }
  });
  tearDownAll(() {
    removeTestStrings();
    ServiceLocator.instance.unregister<AppColors>();
  });
}

/// Runs [screen] in a router whose payment route answers [result] at once,
/// and whose other destinations just show their path.
class PaymentApp {
  final Widget screen;
  final PaymentResult result;
  final bool online;

  /// What the payment route was opened for.
  final List<PaymentRequest> requested = <PaymentRequest>[];

  PaymentApp({required this.screen, required this.result, this.online = true});

  late final GoRouter router = GoRouter(
    initialLocation: '/screen',
    routes: <RouteBase>[
      GoRoute(path: '/screen', builder: (_, _) => screen),
      GoRoute(
        path: AppRoutes.payment,
        builder: (_, GoRouterState state) {
          requested.add(state.extra! as PaymentRequest);
          return _AutoPayment(result);
        },
      ),
      for (final String path in <String>[
        AppRoutes.home,
        AppRoutes.parcels,
        AppRoutes.orderTracking,
        AppRoutes.c2cParcel,
      ])
        GoRoute(
          path: path,
          builder: (_, GoRouterState state) =>
              Scaffold(body: Text('at ${state.matchedLocation}')),
        ),
    ],
  );

  Future<void> pump(WidgetTester tester) async {
    tester.view
      // Wide: the test font's letters are as wide as they are tall.
      ..physicalSize = const Size(600, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(600, 2400),
        builder: (_, _) => BlocProvider<PaymentAvailabilityCubit>(
          create: (_) => PaymentAvailabilityCubit(
            repository: FakePaymentsRepository()..enabled = Right<Failure, bool>(online),
          )..load(),
          child: MaterialApp.router(theme: appTheme, routerConfig: router),
        ),
      ),
    );
    await settle(tester);
  }

  /// Not `pumpAndSettle`: a loading button spins forever.
  static Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

class _AutoPayment extends StatefulWidget {
  final PaymentResult result;

  const _AutoPayment(this.result);

  @override
  State<_AutoPayment> createState() => _AutoPaymentState();
}

class _AutoPaymentState extends State<_AutoPayment> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop(widget.result);
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
