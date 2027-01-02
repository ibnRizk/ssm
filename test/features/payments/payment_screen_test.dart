import 'package:dartz/dartz.dart' show Left, Right, Either;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ssm/config/routes/app_routes.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/payments/domain/entities/online_payment.dart';
import 'package:ssm/features/payments/domain/repos/payments_repository.dart';
import 'package:ssm/features/payments/presentation/cubit/payment_cubit.dart';
import 'package:ssm/features/payments/presentation/screens/payment_screen.dart';
import 'package:ssm/features/payments/presentation/utils/open_payment.dart';

import '../../helpers/fake_payments_repository.dart';
import '../../helpers/payment_app.dart';

OnlinePayment _payment(PaymentStatus status) => OnlinePayment(
  id: 'pay-1',
  url: Uri.parse('https://checkout.moyasar.com/pay-1'),
  status: status,
  amount: 45.5,
  orderId: 100,
);

Either<Failure, OnlinePayment> _ok(PaymentStatus status) =>
    Right<Failure, OnlinePayment>(_payment(status));

void main() {
  installScreenDependencies();

  late FakePaymentsRepository repository;
  PaymentResult? result;

  setUp(() {
    result = null;
    repository = FakePaymentsRepository()
      ..created = <Either<Failure, OnlinePayment>>[_ok(PaymentStatus.pending)]
      ..statuses = <Either<Failure, OnlinePayment>>[_ok(PaymentStatus.paid)];
  });

  /// Opens the real screen through `openPayment`; "return" and "broken" on
  /// the stand-in page are what the web view reports.
  Future<void> open(
    WidgetTester tester, [
    PaymentSubject subject = PaymentSubject.parcel,
  ]) async {
    final GoRouter router = GoRouter(
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, _) => TextButton(
            onPressed: () async => result = await openPayment(
              context,
              PaymentRequest(subject: subject, id: 12),
            ),
            child: const Text('open'),
          ),
        ),
        GoRoute(
          path: AppRoutes.payment,
          builder: (_, GoRouterState state) => BlocProvider<PaymentCubit>(
            create: (_) => PaymentCubit(
              request: state.extra! as PaymentRequest,
              repository: repository,
              wait: (_) async {},
            )..start(),
            child: PaymentScreen(
              pageBuilder: (Uri url, VoidCallback back, VoidCallback broken) =>
                  Column(
                    children: <Widget>[
                      Text('$url'),
                      TextButton(onPressed: back, child: const Text('return')),
                      TextButton(
                        onPressed: broken,
                        child: const Text('broken'),
                      ),
                    ],
                  ),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) =>
            MaterialApp.router(theme: appTheme, routerConfig: router),
      ),
    );
    await tester.tap(find.text('open'));
    await PaymentApp.settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await PaymentApp.settle(tester);
  }

  testWidgets('shows the page of the link', (WidgetTester tester) async {
    await open(tester);

    expect(find.text('https://checkout.moyasar.com/pay-1'), findsOneWidget);
  });

  testWidgets('paid: says so with the amount, and answers paid', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tap(tester, 'return');
    expect(find.text(Strings.paymentPaidTitle), findsOneWidget);
    expect(find.textContaining('45.5'), findsOneWidget);

    await tap(tester, Strings.paymentContinue);

    expect(result, const PaymentResult(PaymentOutcome.paid, orderId: 100));
  });

  testWidgets('a failed parcel payment can be tried again', (
    WidgetTester tester,
  ) async {
    repository.statuses = <Either<Failure, OnlinePayment>>[
      _ok(PaymentStatus.failed),
    ];
    await open(tester);
    await tap(tester, 'return');
    expect(find.text(Strings.paymentFailedTitle), findsOneWidget);

    await tap(tester, Strings.paymentTryAgain);

    expect(find.text('https://checkout.moyasar.com/pay-1'), findsOneWidget);
    expect(repository.createRequests, hasLength(2));
  });

  testWidgets('a failed order payment offers no retry', (
    WidgetTester tester,
  ) async {
    repository.statuses = <Either<Failure, OnlinePayment>>[
      _ok(PaymentStatus.failed),
    ];
    await open(tester, PaymentSubject.order);

    await tap(tester, 'return');

    expect(find.text(Strings.paymentFailedOrderBody), findsOneWidget);
    expect(find.text(Strings.paymentTryAgain), findsNothing);
  });

  testWidgets('unconfirmed is never worded as failed', (
    WidgetTester tester,
  ) async {
    repository.statuses = <Either<Failure, OnlinePayment>>[
      const Left<Failure, OnlinePayment>(NetworkFailure()),
    ];
    await open(tester);

    await tap(tester, 'return');

    expect(find.text(Strings.paymentUnconfirmedTitle), findsOneWidget);
    expect(find.text(Strings.paymentFailedTitle), findsNothing);
    await tap(tester, Strings.paymentClose);
    expect(result?.outcome, PaymentOutcome.unconfirmed);
  });

  testWidgets('each refusal to start has its own words', (
    WidgetTester tester,
  ) async {
    for (final (String code, String title) in <(String, String)>[
      (PaymentErrorCode.notPayable, Strings.paymentNotPayableTitle),
      (PaymentErrorCode.unavailable, Strings.paymentUnavailableTitle),
      (PaymentErrorCode.gatewayError, Strings.paymentStartFailedTitle),
    ]) {
      repository = FakePaymentsRepository()
        ..created = <Either<Failure, OnlinePayment>>[
          Left<Failure, OnlinePayment>(ServerFailure(code: code)),
        ];

      await open(tester);

      expect(find.text(title), findsOneWidget, reason: code);
      await tap(tester, Strings.paymentClose);
    }
  });

  testWidgets('back from the page asks first; staying keeps it', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.binding.handlePopRoute();
    await PaymentApp.settle(tester);
    expect(find.text(Strings.paymentLeaveTitle), findsOneWidget);

    await tap(tester, Strings.paymentLeaveStay);

    expect(find.text('https://checkout.moyasar.com/pay-1'), findsOneWidget);
    expect(repository.statusRequests, isEmpty);
  });

  testWidgets('leaving an unpaid page closes it as not paid', (
    WidgetTester tester,
  ) async {
    repository.statuses = <Either<Failure, OnlinePayment>>[
      _ok(PaymentStatus.pending),
    ];
    await open(tester);
    await tester.binding.handlePopRoute();
    await PaymentApp.settle(tester);

    await tap(tester, Strings.paymentLeaveConfirm);

    expect(result?.outcome, PaymentOutcome.notPaid);
  });

  testWidgets('leaving right after paying still shows it is paid', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.binding.handlePopRoute();
    await PaymentApp.settle(tester);

    await tap(tester, Strings.paymentLeaveConfirm);

    expect(find.text(Strings.paymentPaidTitle), findsOneWidget);
  });

  testWidgets('back from the bank app, a finished payment shows', (
    WidgetTester tester,
  ) async {
    await open(tester);
    for (final AppLifecycleState state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await PaymentApp.settle(tester);

    expect(find.text(Strings.paymentPaidTitle), findsOneWidget);
  });
}
