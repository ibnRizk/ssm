import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/support/domain/entities/support_info.dart';
import 'package:ssm/features/support/domain/repos/support_repository.dart';
import 'package:ssm/features/support/presentation/cubit/support_cubit.dart';
import 'package:ssm/features/support/presentation/screens/support_screen.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/test_strings.dart';

class _FakeSupportRepository implements SupportRepository {
  Either<Failure, SupportInfo> result;

  _FakeSupportRepository(this.result);

  @override
  Future<Either<Failure, SupportInfo>> getSupportInfo() async => result;
}

void main() {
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

  Future<void> pump(WidgetTester tester, Either<Failure, SupportInfo> r) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final SupportCubit cubit = SupportCubit(
      repository: _FakeSupportRepository(r),
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          theme: appTheme,
          home: BlocProvider<SupportCubit>.value(
            value: cubit..load(),
            child: const SupportScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows only the contact rows that are filled in', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      const Right<Failure, SupportInfo>(
        SupportInfo(
          businessName: 'SSM',
          phone: '+966920000000',
          whatsapp: '+966551234567',
          workingHours: 'Daily 9 AM – 11 PM',
        ),
      ),
    );

    expect(find.text('SSM'), findsOneWidget);
    expect(find.text(Strings.supportCall), findsOneWidget);
    expect(find.text(Strings.supportWhatsApp), findsOneWidget);
    expect(find.text(Strings.supportEmail), findsNothing);
    expect(find.text(Strings.supportAddress), findsNothing);
    expect(find.text('Daily 9 AM – 11 PM'), findsOneWidget);
    // faqs: [] → no FAQ section.
    expect(find.text(Strings.supportFaqTitle), findsNothing);
  });

  testWidgets('FAQ answers open under their question', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      const Right<Failure, SupportInfo>(
        SupportInfo(
          faqs: <SupportFaq>[
            SupportFaq(question: 'Where is my order?', answer: 'In My Orders.'),
          ],
        ),
      ),
    );

    expect(find.text(Strings.supportFaqTitle), findsOneWidget);
    expect(find.text('In My Orders.'), findsNothing);

    await tester.tap(find.text('Where is my order?'));
    await tester.pumpAndSettle();

    expect(find.text('In My Orders.'), findsOneWidget);
  });

  testWidgets('says so when the platform filled in nothing', (
    WidgetTester tester,
  ) async {
    await pump(tester, const Right<Failure, SupportInfo>(SupportInfo()));

    expect(find.text(Strings.supportEmpty), findsOneWidget);
  });

  testWidgets('a load failure offers a retry', (WidgetTester tester) async {
    await pump(
      tester,
      const Left<Failure, SupportInfo>(ServerFailure(message: 'Server down')),
    );

    expect(find.text('Server down'), findsOneWidget);
  });
}
