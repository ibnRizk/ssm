import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/checkout/domain/repos/checkout_repository.dart';
import 'package:ssm/features/checkout/presentation/cubit/checkout_state.dart';
import 'package:ssm/features/checkout/presentation/widgets/order_confirmation_summary_card.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/test_strings.dart';

void main() {
  group('isStoreUnavailableRefusal', () {
    test('a closed-store refusal, by code or message, in either language', () {
      for (final Failure failure in <Failure>[
        const ServerFailure(code: 'store_closed'),
        const ServerFailure(code: 'store-not-available'),
        const ServerFailure(message: 'The store is currently closed.'),
        const ServerFailure(message: 'Store is not accepting orders'),
        const ServerFailure(message: 'المتجر مغلق حالياً'),
        const ForbiddenFailure(message: 'المتجر غير متاح الآن'),
      ]) {
        expect(isStoreUnavailableRefusal(failure), isTrue, reason: '$failure');
      }
    });

    test('anything else is not', () {
      for (final Failure failure in <Failure>[
        const ServerFailure(message: 'The address field is required.'),
        const ForbiddenFailure(code: OrderRefusalCode.coordinates),
        const ServerFailure(),
        const NetworkFailure(message: 'closed connection'),
      ]) {
        expect(isStoreUnavailableRefusal(failure), isFalse, reason: '$failure');
      }
    });
  });

  group('OrderConfirmationSummaryCard', () {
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

    Future<void> pump(
      WidgetTester tester,
      CheckoutQuote quote, {
      VoidCallback? onBackToStore,
      VoidCallback? onRetry,
    }) => tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: OrderConfirmationSummaryCard(
              quote: quote,
              onRetry: onRetry ?? () {},
              onBackToStore: onBackToStore,
            ),
          ),
        ),
      ),
    );

    testWidgets('a closed store offers the way back, with its message', (
      WidgetTester tester,
    ) async {
      int back = 0;
      await pump(
        tester,
        const CheckoutQuoteError(
          ServerFailure(message: 'The store is currently closed.'),
        ),
        onBackToStore: () => back++,
      );

      expect(find.text('The store is currently closed.'), findsOneWidget);
      expect(find.text(Strings.retry), findsNothing);
      await tester.tap(find.text(Strings.checkoutBackToStore));
      expect(back, 1);
    });

    testWidgets('any other quote failure keeps the retry', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        const CheckoutQuoteError(NetworkFailure(message: 'Offline')),
        onBackToStore: () {},
      );

      expect(find.text(Strings.retry), findsOneWidget);
      expect(find.text(Strings.checkoutBackToStore), findsNothing);
    });

    testWidgets('without a known store there is only the retry', (
      WidgetTester tester,
    ) async {
      await pump(
        tester,
        const CheckoutQuoteError(ServerFailure(message: 'Store closed')),
      );

      expect(find.text(Strings.retry), findsOneWidget);
    });
  });
}
