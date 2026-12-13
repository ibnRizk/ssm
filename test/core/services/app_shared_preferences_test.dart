import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/services/local_storage/app_shared_preferences.dart';

const GeoPoint _riyadh = GeoPoint(latitude: 24.7136, longitude: 46.6753);

void main() {
  late AppSharedPreferencesImpl prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = AppSharedPreferencesImpl(
      instance: await SharedPreferences.getInstance(),
    );
  });

  group('AppSharedPreferences — browsing pin', () {
    test('round-trip with a label', () async {
      await prefs.saveBrowsingPin((point: _riyadh, label: 'Riyadh center'));

      final BrowsingPin? pin = prefs.getBrowsingPin();

      expect(pin?.point, _riyadh);
      expect(pin?.label, 'Riyadh center');
    });

    test('round-trip with a null label stores an empty string, reads back null',
        () async {
      await prefs.saveBrowsingPin((point: _riyadh, label: null));

      final BrowsingPin? pin = prefs.getBrowsingPin();

      expect(pin?.point, _riyadh);
      expect(pin?.label, isNull);
    });

    test('getBrowsingPin returns null when no pin has been saved', () {
      expect(prefs.getBrowsingPin(), isNull);
    });

    test('removeBrowsingPin clears the saved pin', () async {
      await prefs.saveBrowsingPin((point: _riyadh, label: 'Home'));

      await prefs.removeBrowsingPin();

      expect(prefs.getBrowsingPin(), isNull);
    });

    test('removeBrowsingPin also clears the legacy deliveryAddressId key',
        () async {
      // Simulate the legacy key being present from an older build.
      await prefs.instance.setInt('deliveryAddressId', 7);
      expect(prefs.instance.getInt('deliveryAddressId'), 7);

      await prefs.removeBrowsingPin();

      expect(prefs.instance.getInt('deliveryAddressId'), isNull);
    });

    test('getBrowsingPin returns null when latitude is not a number', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'browsingPin': <String>['not-a-number', '46.6753'],
      });
      final AppSharedPreferencesImpl bad = AppSharedPreferencesImpl(
        instance: await SharedPreferences.getInstance(),
      );

      expect(bad.getBrowsingPin(), isNull);
    });

    test('getBrowsingPin returns null when longitude is not a number', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'browsingPin': <String>['24.7136', 'bad'],
      });
      final AppSharedPreferencesImpl bad = AppSharedPreferencesImpl(
        instance: await SharedPreferences.getInstance(),
      );

      expect(bad.getBrowsingPin(), isNull);
    });

    test('getBrowsingPin returns null when fewer than two parts are stored',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'browsingPin': <String>['24.7136'],
      });
      final AppSharedPreferencesImpl bad = AppSharedPreferencesImpl(
        instance: await SharedPreferences.getInstance(),
      );

      expect(bad.getBrowsingPin(), isNull);
    });

    test('pin persists across getters — no mutation on read', () async {
      await prefs.saveBrowsingPin((point: _riyadh, label: 'Riyadh'));

      final BrowsingPin? first = prefs.getBrowsingPin();
      final BrowsingPin? second = prefs.getBrowsingPin();

      expect(first?.point, second?.point);
      expect(first?.label, second?.label);
    });
  });
}
