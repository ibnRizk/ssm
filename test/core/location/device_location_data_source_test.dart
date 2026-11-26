import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/device_location_data_source.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

/// Geolocator's platform interface, scripted per test: service state,
/// permission answers, and what reading the position does.
class _FakeGeolocator extends GeolocatorPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission afterRequest = LocationPermission.whileInUse;
  Object? positionError;
  int requests = 0;
  int positionReads = 0;
  LocationSettings? lastSettings;

  /// What the platform cached; null means nothing (the default).
  Position? lastKnown;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return afterRequest;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    positionReads++;
    lastSettings = locationSettings;
    if (positionError case final Object e) throw e;
    return _position(24.71, 46.68, DateTime(2026));
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => lastKnown;
}

Position _position(double latitude, double longitude, DateTime at) => Position(
  latitude: latitude,
  longitude: longitude,
  timestamp: at,
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

final DateTime _now = DateTime(2026, 11, 26, 12);

Matcher _throwsLocation(LocationFailureReason reason) => throwsA(
  isA<LocationException>().having(
    (LocationException e) => e.reason,
    'reason',
    reason,
  ),
);

void main() {
  late _FakeGeolocator platform;
  late DeviceLocationDataSourceImpl source;

  setUp(() {
    platform = _FakeGeolocator();
    source = DeviceLocationDataSourceImpl(
      platform: platform,
      canAskToEnableService: true,
      now: () => _now,
    );
  });

  group('location services off', () {
    test('asked to turn them on, reads the position — the in-app prompt '
        'that turns them on', () async {
      platform.serviceEnabled = false;

      expect(
        await source.getCurrentLocation(askToEnableService: true),
        const GeoPoint(latitude: 24.71, longitude: 46.68),
      );
      expect(platform.positionReads, 1);
    });

    test('the prompt declined is serviceDisabled', () {
      platform
        ..serviceEnabled = false
        ..positionError = const LocationServiceDisabledException();

      expect(
        source.getCurrentLocation(askToEnableService: true),
        _throwsLocation(LocationFailureReason.serviceDisabled),
      );
    });

    test('not asked to, fails without prompting', () async {
      platform.serviceEnabled = false;

      await expectLater(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.serviceDisabled),
      );
      expect(platform.positionReads, 0);
    });

    test('without an in-app prompt (iOS), fails without prompting', () async {
      platform.serviceEnabled = false;
      source = DeviceLocationDataSourceImpl(
        platform: platform,
        canAskToEnableService: false,
      );

      await expectLater(
        source.getCurrentLocation(askToEnableService: true),
        _throwsLocation(LocationFailureReason.serviceDisabled),
      );
      expect(platform.positionReads, 0);
    });

    test('access denied is reported before asking to turn them on', () {
      platform
        ..serviceEnabled = false
        ..permission = LocationPermission.deniedForever;

      expect(
        source.getCurrentLocation(askToEnableService: true),
        _throwsLocation(LocationFailureReason.deniedForever),
      );
    });
  });

  group('speed', () {
    test('services off: fails at once — no permission check, no fix', () async {
      platform
        ..serviceEnabled = false
        ..permission = LocationPermission.denied;

      await expectLater(
        source.getCurrentLocation(coarse: true),
        _throwsLocation(LocationFailureReason.serviceDisabled),
      );
      expect(platform.requests, 0);
      expect(platform.positionReads, 0);
    });

    test('a coarse read asks for medium accuracy with a short limit', () async {
      await source.getCurrentLocation(coarse: true);

      expect(platform.lastSettings?.accuracy, LocationAccuracy.medium);
      expect(platform.lastSettings?.timeLimit, const Duration(seconds: 6));
    });

    test('a precise read keeps high accuracy', () async {
      await source.getCurrentLocation();

      expect(platform.lastSettings?.accuracy, LocationAccuracy.high);
      expect(platform.lastSettings?.timeLimit, const Duration(seconds: 10));
    });

    test('the "Turn on location" dialog gets time for the customer to '
        'read it', () async {
      platform.serviceEnabled = false;

      await source.getCurrentLocation(askToEnableService: true, coarse: true);

      expect(platform.lastSettings?.timeLimit, const Duration(seconds: 30));
    });

    test('a coarse read accepts a last known fix minutes old', () async {
      platform.lastKnown = _position(
        21.54,
        39.17,
        _now.subtract(const Duration(minutes: 3)),
      );

      expect(
        await source.getCurrentLocation(coarse: true),
        const GeoPoint(latitude: 21.54, longitude: 39.17),
      );
      expect(platform.positionReads, 0);
    });

    test('without requestPermission, access not yet granted fails without '
        'prompting', () async {
      platform.permission = LocationPermission.denied;

      await expectLater(
        source.getCurrentLocation(requestPermission: false),
        _throwsLocation(LocationFailureReason.permissionDenied),
      );
      expect(platform.requests, 0);
    });
  });

  group('last known fix', () {
    test('a recent one is used without waiting for a new fix', () async {
      platform.lastKnown = _position(
        21.54,
        39.17,
        _now.subtract(const Duration(seconds: 30)),
      );

      expect(
        await source.getCurrentLocation(),
        const GeoPoint(latitude: 21.54, longitude: 39.17),
      );
      expect(platform.positionReads, 0);
    });

    test('an old one — maybe another city — is ignored', () async {
      platform.lastKnown = _position(
        30.04,
        31.37,
        _now.subtract(const Duration(hours: 3)),
      );

      expect(
        await source.getCurrentLocation(),
        const GeoPoint(latitude: 24.71, longitude: 46.68),
      );
      expect(platform.positionReads, 1);
    });
  });

  test('returns the fix as a GeoPoint', () async {
    expect(
      await source.getCurrentLocation(),
      const GeoPoint(latitude: 24.71, longitude: 46.68),
    );
  });

  test('asks for permission once when not yet granted', () async {
    platform.permission = LocationPermission.denied;

    await source.getCurrentLocation();

    expect(platform.requests, 1);
  });

  group('maps every failure to a typed LocationException', () {
    test('location services off', () {
      platform.serviceEnabled = false;

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.serviceDisabled),
      );
    });

    test('permission refused at the prompt', () {
      platform
        ..permission = LocationPermission.denied
        ..afterRequest = LocationPermission.denied;

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.permissionDenied),
      );
    });

    test('permission denied forever', () {
      platform.permission = LocationPermission.deniedForever;

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.deniedForever),
      );
    });

    test('unableToDetermine that turns out to be a refusal', () {
      platform
        ..permission = LocationPermission.unableToDetermine
        ..positionError = const PermissionDeniedException('denied');

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.permissionDenied),
      );
    });

    test('services switched off while reading the position', () {
      platform.positionError = const LocationServiceDisabledException();

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.serviceDisabled),
      );
    });

    test('no fix in time', () {
      platform.positionError = TimeoutException('no fix');

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.unavailable),
      );
    });

    test('a GPS error (weak signal)', () {
      platform.positionError = const PositionUpdateException('weak signal');

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.unavailable),
      );
    });

    test('a permission prompt already open', () {
      platform
        ..permission = LocationPermission.whileInUse
        ..positionError = const PermissionRequestInProgressException(
          'already requesting',
        );

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.unavailable),
      );
    });

    test('a platform channel error', () {
      platform.positionError = PlatformException(code: 'ERROR');

      expect(
        source.getCurrentLocation(),
        _throwsLocation(LocationFailureReason.unavailable),
      );
    });
  });
}
