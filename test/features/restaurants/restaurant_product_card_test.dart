import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/money_format.dart';
import 'package:ssm/features/cart/domain/entities/cart.dart';
import 'package:ssm/features/cart/domain/repos/cart_repository.dart';
import 'package:ssm/features/cart/presentation/cubit/cart_cubit.dart';
import 'package:ssm/features/catalog/domain/entities/store_item.dart';
import 'package:ssm/features/catalog/presentation/widgets/offer_badge.dart';
import 'package:ssm/features/catalog/presentation/widgets/offer_countdown.dart';
import 'package:ssm/features/restaurants/presentation/widgets/restaurant_product_card.dart';

import '../../helpers/test_strings.dart';

class _UnusedCartRepository implements CartRepository {
  @override
  Future<Either<Failure, Cart>> noSuchMethod(Invocation invocation) =>
      throw UnimplementedError();
}

StoreItem _item({ItemOffer? offer}) =>
    StoreItem(id: 1, name: 'Meal', price: 9.5, offer: offer);

ItemOffer _offer({DateTime? endsAt}) => ItemOffer(
  discount: 20,
  discountType: DiscountType.percent,
  priceBefore: 9.5,
  priceAfter: 7.6,
  endsAt: endsAt,
);

void main() {
  setUpAll(installEnglishStrings);
  tearDownAll(removeTestStrings);

  Future<void> pump(WidgetTester tester, StoreItem item) => tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(
        theme: appTheme,
        home: BlocProvider<CartCubit>(
          create: (_) => CartCubit(repository: _UnusedCartRepository()),
          child: Scaffold(body: RestaurantProductCard(item: item, storeId: 7)),
        ),
      ),
    ),
  );

  testWidgets('no offer: just the price', (WidgetTester tester) async {
    await pump(tester, _item());

    expect(find.text(formatSar(9.5)), findsOneWidget);
    expect(find.byType(OfferBadge), findsNothing);
    expect(find.byType(OfferCountdown), findsNothing);
  });

  testWidgets('an offer shows both prices and the badge', (
    WidgetTester tester,
  ) async {
    await pump(tester, _item(offer: _offer()));

    expect(find.text(formatSar(7.6)), findsOneWidget);
    final Text before = tester.widget(find.text(formatSar(9.5)));
    expect(before.style?.decoration, TextDecoration.lineThrough);
    expect(find.text('-20%'), findsOneWidget);
  });

  testWidgets('an offer without an end has no countdown', (
    WidgetTester tester,
  ) async {
    await pump(tester, _item(offer: _offer()));

    expect(find.byType(OfferCountdown), findsNothing);
  });

  testWidgets('an offer ending within a day counts down', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      _item(
        offer: _offer(
          endsAt: DateTime.now().add(const Duration(hours: 2, minutes: 30)),
        ),
      ),
    );

    expect(find.textContaining('02:29:'), findsOneWidget);
  });

  testWidgets('an offer that ends on screen goes back to the full price', (
    WidgetTester tester,
  ) async {
    final DateTime endsAt = DateTime.now().add(const Duration(seconds: 1));
    await pump(tester, _item(offer: _offer(endsAt: endsAt)));
    expect(find.byType(OfferBadge), findsOneWidget);

    // The card reads the real clock; the timer runs on the test's.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(find.byType(OfferBadge), findsNothing);
    expect(find.text(formatSar(9.5)), findsOneWidget);
  });
}
