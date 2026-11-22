import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request_details.dart';
import 'package:ssm/features/pharmacy/domain/repos/pharmacy_requests_repository.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_request_cubit.dart';
import 'package:ssm/features/pharmacy/presentation/screens/pharmacy_request_screen.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/test_strings.dart';

class _FakeRepository implements PharmacyRequestsRepository {
  PharmacyRequestDetails request;
  Either<Failure, Unit> reject = const Right<Failure, Unit>(unit);
  Either<Failure, PharmacyQuoteAcceptance> accept =
      const Right<Failure, PharmacyQuoteAcceptance>(
        PharmacyQuoteAcceptance(orderId: 1),
      );
  int rejectCalls = 0;

  _FakeRepository(this.request);

  @override
  Future<Either<Failure, PharmacyRequestDetails>> getRequest(int id) async =>
      Right<Failure, PharmacyRequestDetails>(request);

  @override
  Future<Either<Failure, Uint8List>> getPrescription(int id) async =>
      const Left<Failure, Uint8List>(NetworkFailure());

  @override
  Future<Either<Failure, PharmacyQuoteAcceptance>> acceptQuote(int id) async =>
      accept;

  @override
  Future<Either<Failure, Unit>> rejectQuote(int id) async {
    rejectCalls++;
    return reject;
  }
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

  Future<void> pump(WidgetTester tester, _FakeRepository repository) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final PharmacyRequestCubit cubit = PharmacyRequestCubit(
      requestId: 13,
      repository: repository,
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          theme: appTheme,
          home: BlocProvider<PharmacyRequestCubit>.value(
            value: cubit..load(),
            child: const PharmacyRequestScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a quoted request shows the total before accepting', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      _FakeRepository(
        const PharmacyRequestDetails(
          id: 13,
          status: PharmacyRequestStatus.quoted,
          medicineSummary: 'Panadol x2',
          medicineAmount: 90,
          deliveryFee: 33,
          totalAmount: 123,
        ),
      ),
    );

    expect(find.text(Strings.pharmacyRequestTitle(13)), findsOneWidget);
    expect(find.text('Panadol x2'), findsOneWidget);
    expect(find.textContaining('123'), findsOneWidget);
    expect(find.text(Strings.pharmacyRequestAccept), findsOneWidget);
    expect(find.text(Strings.pharmacyRequestReject), findsOneWidget);
  });

  testWidgets('no Accept / Reject once the quote is answered', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      _FakeRepository(
        const PharmacyRequestDetails(
          id: 13,
          status: PharmacyRequestStatus.declined,
          medicineAmount: 90,
        ),
      ),
    );

    expect(find.text(Strings.pharmacyRequestStatusDeclined), findsOneWidget);
    expect(find.text(Strings.pharmacyRequestAccept), findsNothing);
  });

  testWidgets('rejecting asks first, then reports it', (
    WidgetTester tester,
  ) async {
    final _FakeRepository repository = _FakeRepository(
      const PharmacyRequestDetails(
        id: 13,
        status: PharmacyRequestStatus.quoted,
        medicineAmount: 90,
      ),
    );
    await pump(tester, repository);

    await tester.tap(find.text(Strings.pharmacyRequestReject));
    await tester.pumpAndSettle();
    expect(find.text(Strings.pharmacyRequestRejectTitle), findsOneWidget);
    expect(repository.rejectCalls, 0);

    // The dialog's own Reject button.
    await tester.tap(find.text(Strings.pharmacyRequestReject).last);
    await tester.pumpAndSettle();

    expect(repository.rejectCalls, 1);
    expect(find.text(Strings.pharmacyRequestRejectedToast), findsOneWidget);
  });

  testWidgets('a quote that changed meanwhile is explained', (
    WidgetTester tester,
  ) async {
    final _FakeRepository repository =
        _FakeRepository(
            const PharmacyRequestDetails(
              id: 13,
              status: PharmacyRequestStatus.quoted,
              medicineAmount: 90,
            ),
          )
          ..accept = const Left<Failure, PharmacyQuoteAcceptance>(
            ServerFailure(code: pharmacyQuoteNotActionableCode),
          );
    await pump(tester, repository);

    await tester.tap(find.text(Strings.pharmacyRequestAccept));
    await tester.pumpAndSettle();

    expect(find.text(Strings.pharmacyQuoteNotActionable), findsOneWidget);
  });

  testWidgets('the pharmacy reason shows on a declined request', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      _FakeRepository(
        const PharmacyRequestDetails(
          id: 13,
          status: PharmacyRequestStatus.rejected,
          rejectionReason: 'Out of stock',
        ),
      ),
    );

    expect(find.text('Out of stock'), findsOneWidget);
  });
}
