import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../error/exceptions.dart';
import '../error/failures.dart';
import 'geo_point.dart';

/// The device GPS, behind an interface so repositories stay unit-testable.
abstract class DeviceLocationDataSource {
  /// Throws only [LocationException] — never a geolocator type — when
  /// services are off, access is denied, or no fix arrives.
  ///
  /// With [askToEnableService], location services that are off are turned
  /// on in-app where the platform offers it (Android's "Turn on location"
  /// dialog); declining it is [LocationFailureReason.serviceDisabled].
  ///
  /// Without [requestPermission], access that isn't granted yet fails
  /// instead of prompting — for background reads. [coarse] trades
  /// precision (~100 m) for a faster fix and accepts an older cached one —
  /// enough to find a delivery zone.
  Future<GeoPoint> getCurrentLocation({
    bool askToEnableService = false,
    bool requestPermission = true,
    bool coarse = false,
  });

  /// Whether [getCurrentLocation] can ask to turn location services on
  /// in-app. Where it can't (iOS), only the settings can.
  bool get canAskToEnableService;

  /// Opens where the customer can fix [reason]: the device's location
  /// settings when location services are off, else the app's settings.
  /// False when they couldn't be opened.
  Future<bool> openSettingsFor(LocationFailureReason reason);
}

class DeviceLocationDataSourceImpl implements DeviceLocationDataSource {
  /// Geolocator's platform interface (what its static API delegates to),
  /// injected so tests can make it fail in each way it can.
  final GeolocatorPlatform _platform;

  @override
  final bool canAskToEnableService;

  /// [now] dates the last known fix; injectable for tests.
  final DateTime Function() _now;

  DeviceLocationDataSourceImpl({
    GeolocatorPlatform? platform,
    bool? canAskToEnableService,
    DateTime Function()? now,
  }) : _platform = platform ?? GeolocatorPlatform.instance,
       // Geolocator's fused client shows the system dialog on Android.
       canAskToEnableService =
           canAskToEnableService ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
       _now = now ?? DateTime.now;

  /// A precise fix waits this long, a coarse one less — Wi-Fi and cell
  /// positioning answer in a second or two when they can at all.
  static const Duration _preciseTimeLimit = Duration(seconds: 10);
  static const Duration _coarseTimeLimit = Duration(seconds: 6);

  /// While the "Turn on location" dialog is up the clock runs on the
  /// customer reading it, not on the GPS.
  static const Duration _serviceDialogTimeLimit = Duration(seconds: 30);

  /// A last known fix this recent is used as-is — no wait for a new one. A
  /// zone is kilometres wide, so a coarse read accepts an older one.
  static const Duration _freshPreciseFix = Duration(minutes: 1);
  static const Duration _freshCoarseFix = Duration(minutes: 5);

  /// The one boundary where geolocator errors become [LocationException]s,
  /// so the UI can tell "turn on GPS" from "allow access" from "try again".
  @override
  Future<GeoPoint> getCurrentLocation({
    bool askToEnableService = false,
    bool requestPermission = true,
    bool coarse = false,
  }) async {
    try {
      return await _locate(
        askToEnableService: askToEnableService,
        requestPermission: requestPermission,
        coarse: coarse,
      );
    } on LocationException {
      rethrow;
    } on LocationServiceDisabledException {
      throw const LocationException(
        reason: LocationFailureReason.serviceDisabled,
      );
    } on PermissionDeniedException {
      // Also covers `unableToDetermine` turning out to mean "denied".
      throw const LocationException(
        reason: LocationFailureReason.permissionDenied,
      );
    } on TimeoutException {
      throw const LocationException(reason: LocationFailureReason.unavailable);
    } catch (_) {
      // PositionUpdateException (no usable fix), a permission prompt
      // already open, platform channel errors — all "try again" for the
      // customer.
      throw const LocationException(reason: LocationFailureReason.unavailable);
    }
  }

  @override
  Future<bool> openSettingsFor(LocationFailureReason reason) async {
    try {
      return reason == LocationFailureReason.serviceDisabled
          ? await _platform.openLocationSettings()
          : await _platform.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  Future<GeoPoint> _locate({
    required bool askToEnableService,
    required bool requestPermission,
    required bool coarse,
  }) async {
    // First, and cheap: with services off there's no fix to wait for.
    final bool serviceOn = await _platform.isLocationServiceEnabled();
    // Reading the position with services off is what shows the in-app
    // dialog — only when asked to, and where there is one.
    final bool showsServiceDialog =
        !serviceOn && askToEnableService && canAskToEnableService;
    if (!serviceOn && !showsServiceDialog) {
      throw const LocationException(
        reason: LocationFailureReason.serviceDisabled,
      );
    }

    LocationPermission permission = await _platform.checkPermission();
    if (permission == LocationPermission.denied && requestPermission) {
      permission = await _platform.requestPermission();
    }
    switch (permission) {
      case LocationPermission.denied:
        throw const LocationException(
          reason: LocationFailureReason.permissionDenied,
        );
      case LocationPermission.deniedForever:
        throw const LocationException(
          reason: LocationFailureReason.deniedForever,
        );
      // `unableToDetermine` (web): try anyway — a refusal then arrives as
      // PermissionDeniedException and is mapped above.
      case LocationPermission.whileInUse ||
          LocationPermission.always ||
          LocationPermission.unableToDetermine:
        break;
    }

    if (serviceOn) {
      final Duration maxAge = coarse ? _freshCoarseFix : _freshPreciseFix;
      if (await _freshLastKnown(maxAge) case final Position last) {
        return GeoPoint(latitude: last.latitude, longitude: last.longitude);
      }
    }

    final Position position = await _platform.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: coarse ? LocationAccuracy.medium : LocationAccuracy.high,
        timeLimit: showsServiceDialog
            ? _serviceDialogTimeLimit
            : (coarse ? _coarseTimeLimit : _preciseTimeLimit),
      ),
    );
    return GeoPoint(latitude: position.latitude, longitude: position.longitude);
  }

  /// Null when there's none, it's older than [maxAge], or the platform has
  /// no cache (web) — then a new fix is read.
  Future<Position?> _freshLastKnown(Duration maxAge) async {
    try {
      final Position? last = await _platform.getLastKnownPosition();
      if (last == null) return null;
      return _now().difference(last.timestamp) <= maxAge ? last : null;
    } catch (_) {
      return null;
    }
  }
}
