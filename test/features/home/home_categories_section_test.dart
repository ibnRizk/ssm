import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ssm/config/routes/app_routes.dart';
import 'package:ssm/core/session/session_cubit.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/widgets/login_required_sheet.dart';
import 'package:ssm/features/account/domain/repos/account_repository.dart';
import 'package:ssm/features/catalog/domain/entities/catalog_category.dart';
import 'package:ssm/features/catalog/domain/entities/store.dart';
import 'package:ssm/features/home/presentation/cubit/home_cubit.dart';
import 'package:ssm/features/home/presentation/cubit/home_state.dart';
import 'package:ssm/features/home/presentation/widgets/home_categories_section.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/fake_catalog_repository.dart';
import '../../helpers/fake_session_repository.dart';
import '../../helpers/fake_zone_repository.dart';
import '../../helpers/test_strings.dart';

class _UnusedAccountRepository extends Fake
    implements AccountRepository {}

/// Already loaded, in a zone without a single store.
class _LoadedHomeCubit extends HomeCubit {
  _LoadedHomeCubit(FakeSessionRepository session)
    : super(
        accountRepository: _UnusedAccountRepository(),
        catalogRepository: FakeCatalogRepository(),
        zoneRepository: FakeZoneRepository(),
        sessionRepository: session,
      ) {
    emit(
      const HomeLoaded(
        categories: <CatalogCategory>[
          CatalogCategory(id: 1, name: 'Restaurant'),
          CatalogCategory(
            id: CatalogCategory.pharmacyId,
            name: 'Pharmacy',
            orderingMode: CategoryOrderingMode.request,
          ),
        ],
        stores: <Store>[],
      ),
    );
  }
}

void main() {
  setUpAll(() {
    installEnglishStrings();
    if (!ServiceLocator.instance
        .isRegistered<AppColors>()) {
      ServiceLocator.injectAppColors(AppColors.light);
    }
  });
  tearDownAll(() {
    removeTestStrings();
    ServiceLocator.instance.unregister<AppColors>();
  });

  Future<void> pumpSection(
    WidgetTester tester, {
    required bool signedIn,
  }) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final FakeSessionRepository repository =
        FakeSessionRepository(signedIn: signedIn);
    final SessionCubit session = SessionCubit(
      repository: repository,
    );
    addTearDown(session.close);
    await session.refresh();
    final HomeCubit home = _LoadedHomeCubit(repository);
    addTearDown(home.close);
    final GoRouter router = GoRouter(
      initialLocation: '/home',
      routes: <RouteBase>[
        GoRoute(
          path: '/home',
          builder: (_, _) => Scaffold(
            body: BlocProvider<HomeCubit>.value(
              value: home,
              child: const HomeCategoriesSection(),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.pharmacyOrder,
          builder: (_, _) =>
              const Scaffold(body: Text('pharmacy form')),
        ),
        GoRoute(
          path: '/home/categories/:id',
          builder: (_, GoRouterState state) => Scaffold(
            body: Text(
              'stores of ${state.pathParameters['id']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => BlocProvider<SessionCubit>.value(
          value: session,
          child: MaterialApp.router(
            theme: appTheme,
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'pharmacy opens the request form without any store',
    (WidgetTester tester) async {
      await pumpSection(tester, signedIn: true);

      await tester.tap(find.text('Pharmacy'));
      await tester.pumpAndSettle();

      expect(find.text('pharmacy form'), findsOneWidget);
    },
  );

  testWidgets(
    'a guest is asked to sign in before the pharmacy form',
    (WidgetTester tester) async {
      await pumpSection(tester, signedIn: false);

      await tester.tap(find.text('Pharmacy'));
      await tester.pumpAndSettle();

      expect(
        find.byType(LoginRequiredSheet),
        findsOneWidget,
      );
      expect(find.text('pharmacy form'), findsNothing);
    },
  );

  testWidgets('any other category lists its stores', (
    WidgetTester tester,
  ) async {
    await pumpSection(tester, signedIn: true);

    await tester.tap(find.text('Restaurant'));
    await tester.pumpAndSettle();

    expect(find.text('stores of 1'), findsOneWidget);
  });
}
