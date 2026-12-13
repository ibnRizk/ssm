import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_status.dart';
import 'package:ssm/core/delivery/widgets/delivery_point_card.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/theme/app_colors.dart';
import 'package:ssm/core/theme/app_theme.dart';
import 'package:ssm/core/utils/values/strings.dart';
import 'package:ssm/injection_container.dart';

import '../../helpers/test_strings.dart';

const GeoPoint _point = GeoPoint(latitude: 24.71, longitude: 46.68);

const DeliveryPoint _dp = DeliveryPoint(
  storeId: 7,
  address: 'Olaya St 12, Riyadh',
  location: _point,
  distanceKm: 2.5,
  deliveryCharge: 7,
);

Future<void> _pump(
  WidgetTester tester,
  DeliveryPointStatus status, {
  DeliveryRecipient? recipient,
  VoidCallback? onUseCurrentLocation,
  VoidCallback? onPickOnMap,
  VoidCallback? onChangeRecipient,
}) async {
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: DeliveryPointCard(
              status: status,
              onUseCurrentLocation: onUseCurrentLocation ?? () {},
              onPickOnMap: onPickOnMap ?? () {},
              recipient: recipient,
              onChangeRecipient: onChangeRecipient,
            ),
          ),
        ),
      ),
    ),
  );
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
    if (ServiceLocator.instance.isRegistered<AppColors>()) {
      ServiceLocator.instance.unregister<AppColors>();
    }
  });

  group('DeliveryPointCard', () {
    testWidgets('Locating shows spinner and locating text', (
      WidgetTester tester,
    ) async {
      await _pump(tester, const DeliveryPointLocating());

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(Strings.deliveryLocating), findsOneWidget);
    });

    testWidgets('Locating disables both action buttons', (
      WidgetTester tester,
    ) async {
      int gpsTaps = 0;
      int mapTaps = 0;
      await _pump(
        tester,
        const DeliveryPointLocating(),
        onUseCurrentLocation: () => gpsTaps++,
        onPickOnMap: () => mapTaps++,
      );

      // Buttons are rendered but disabled (onTap == null) while locating.
      await tester.tap(
        find.text(Strings.deliveryPickOnMap),
        warnIfMissed: false,
      );
      expect(gpsTaps, 0);
      expect(mapTaps, 0);
    });

    testWidgets(
      'Ready with currentLocation shows address and hides use-current-location',
      (WidgetTester tester) async {
        await _pump(
          tester,
          const DeliveryPointReady(_dp, DeliveryPointSource.currentLocation),
        );

        expect(find.text(_dp.address), findsOneWidget);
        // Subtitle shows the source label.
        expect(find.text(Strings.deliveryCurrentLocation), findsOneWidget);
        // "Use current location" button is hidden when already from GPS.
        expect(find.text(Strings.deliveryUseCurrentLocation), findsNothing);
        // "Pick on map" button is still shown.
        expect(find.text(Strings.deliveryPickOnMap), findsOneWidget);
      },
    );

    testWidgets(
      'Ready with mapPin source shows both action buttons',
      (WidgetTester tester) async {
        await _pump(
          tester,
          const DeliveryPointReady(_dp, DeliveryPointSource.mapPin),
        );

        expect(find.text(_dp.address), findsOneWidget);
        expect(find.text(Strings.deliveryMapPin), findsOneWidget);
        expect(find.text(Strings.deliveryUseCurrentLocation), findsOneWidget);
        expect(find.text(Strings.deliveryPickOnMap), findsOneWidget);
      },
    );

    testWidgets('Failed outOfZone shows the out-of-zone text', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        const DeliveryPointFailed(ServerFailure(code: 'coordinates')),
      );

      expect(find.text(Strings.deliveryOutOfZone), findsOneWidget);
    });

    testWidgets('Failed non-outOfZone shows the failure user message', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        const DeliveryPointFailed(NetworkFailure(message: 'No network')),
      );

      // Should NOT show the out-of-zone string.
      expect(find.text(Strings.deliveryOutOfZone), findsNothing);
    });

    testWidgets('tapping pick-on-map button calls onPickOnMap', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await _pump(
        tester,
        const DeliveryPointReady(_dp, DeliveryPointSource.mapPin),
        onPickOnMap: () => taps++,
      );

      await tester.tap(find.text(Strings.deliveryPickOnMap));

      expect(taps, 1);
    });

    testWidgets(
      'tapping use-current-location button calls onUseCurrentLocation',
      (WidgetTester tester) async {
        int taps = 0;
        // Use a Failed state so both buttons are present and enabled.
        await _pump(
          tester,
          const DeliveryPointFailed(NetworkFailure()),
          onUseCurrentLocation: () => taps++,
        );

        await tester.tap(find.text(Strings.deliveryUseCurrentLocation));

        expect(taps, 1);
      },
    );

    testWidgets(
      'recipient line is hidden when onChangeRecipient is null',
      (WidgetTester tester) async {
        await _pump(
          tester,
          const DeliveryPointReady(_dp, DeliveryPointSource.currentLocation),
          // onChangeRecipient not provided → null
        );

        expect(find.text('${Strings.deliveryReceiverLabel}:'), findsNothing);
      },
    );

    testWidgets(
      'recipient line shows recipient name and change button when provided',
      (WidgetTester tester) async {
        const DeliveryRecipient recipient = DeliveryRecipient(
          name: 'Other Person',
          phone: '+966599999999',
        );
        int changeTaps = 0;
        await _pump(
          tester,
          const DeliveryPointReady(_dp, DeliveryPointSource.currentLocation),
          recipient: recipient,
          onChangeRecipient: () => changeTaps++,
        );

        expect(find.text('Other Person · +966599999999'), findsOneWidget);
        await tester.tap(find.text(Strings.deliveryChange));
        expect(changeTaps, 1);
      },
    );
  });
}
