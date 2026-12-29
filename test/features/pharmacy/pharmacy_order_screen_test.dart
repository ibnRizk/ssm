import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ssm/config/routes/app_routes.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/location_repository.dart';
import 'package:ssm/core/maps/map_place.dart';
import 'package:ssm/core/media/picked_photo.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/features/pharmacy/domain/entities/pharmacy_request.dart';
import 'package:ssm/features/pharmacy/domain/entities/prescription_image.dart';
import 'package:ssm/features/pharmacy/domain/repos/pharmacy_repository.dart';
import 'package:ssm/features/pharmacy/presentation/cubit/pharmacy_order_cubit.dart';
import 'package:ssm/features/pharmacy/presentation/screens/pharmacy_order_screen.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/fake_catalog_repository.dart';
import '../../helpers/fake_maps_repository.dart';
import '../../helpers/test_strings.dart';

class _FakePharmacyRepository implements PharmacyRepository {
  PharmacyRequestReceipt receipt;
  PharmacyRequestDraft? submitted;

  _FakePharmacyRepository(this.receipt);

  @override
  Future<Either<Failure, PharmacyRequestReceipt>> submit(
    PharmacyRequestDraft draft,
  ) async {
    submitted = draft;
    return Right<Failure, PharmacyRequestReceipt>(receipt);
  }

  @override
  Future<Either<Failure, PrescriptionImage?>> pickPrescription(
    PhotoSource source,
  ) => throw UnimplementedError();
}

class _UnusedLocation implements LocationRepository {
  @override
  Future<Either<Failure, GeoPoint>> getCurrentLocation() =>
      throw UnimplementedError();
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

  /// Home, the form pushed over it (as the home tile does), and the routes
  /// it can lead to. The location is set.
  Future<(GoRouter, _FakePharmacyRepository)> pumpForm(
    WidgetTester tester,
    PharmacyRequestReceipt receipt,
  ) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final _FakePharmacyRepository repository = _FakePharmacyRepository(receipt);
    final PharmacyOrderCubit cubit = PharmacyOrderCubit(
      pharmacyRepository: repository,
      catalogRepository: FakeCatalogRepository(),
      locationRepository: _UnusedLocation(),
      mapsRepository: FakeMapsRepository(),
    );
    addTearDown(cubit.close);
    await cubit.usePin(
      const ResolvedPlace(
        point: GeoPoint(latitude: 21.2, longitude: 41.6),
        address: 'Turbah Mall',
      ),
    );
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
            body: BlocProvider<PharmacyOrderCubit>.value(
              value: cubit,
              child: const PharmacyOrderScreen(),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.orderTracking,
          builder: (_, GoRouterState state) => Scaffold(
            body: Text('tracking ${state.pathParameters.values.single}'),
          ),
        ),
        GoRoute(
          path: AppRoutes.pharmacyRequest,
          builder: (_, GoRouterState state) => Scaffold(
            body: Text('request ${state.pathParameters.values.single}'),
          ),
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
    router.push(AppRoutes.pharmacyOrder);
    await tester.pumpAndSettle();
    return (router, repository);
  }

  Future<void> send(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, 'Panadol');
    await tester.pumpAndSettle();
    final Finder button = find.text(Strings.pharmacySubmitButton);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('a sent request opens its order tracking directly', (
    WidgetTester tester,
  ) async {
    await pumpForm(
      tester,
      const PharmacyRequestReceipt(id: 47, orderId: 100206),
    );

    await send(tester);

    expect(find.text('tracking 100206'), findsOneWidget);
  });

  testWidgets('Back from tracking skips the already-sent form', (
    WidgetTester tester,
  ) async {
    final (GoRouter router, _) = await pumpForm(
      tester,
      const PharmacyRequestReceipt(id: 47, orderId: 100206),
    );
    await send(tester);

    router.pop();
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('without an order yet, the request itself opens', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester, const PharmacyRequestReceipt(id: 47));

    await send(tester);

    expect(find.text('request 47'), findsOneWidget);
  });

  testWidgets('the typed pharmacy name is sent', (WidgetTester tester) async {
    final (_, _FakePharmacyRepository repository) = await pumpForm(
      tester,
      const PharmacyRequestReceipt(id: 47, orderId: 100206),
    );
    await tester.enterText(find.byType(TextField).at(1), 'Al Nahdi');

    await send(tester);

    expect(repository.submitted?.pharmacyName, 'Al Nahdi');
  });

  testWidgets('the form says the medicine is paid per the invoice', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester, const PharmacyRequestReceipt(id: 47));

    expect(find.text(Strings.courierPurchaseNote), findsOneWidget);
  });
}
