import 'dart:async';

import 'package:dartz/dartz.dart';

import '../api/safe_api_call.dart';
import '../error/exceptions.dart';
import '../error/failures.dart';
import '../location/delivery_location.dart';
import '../location/device_location_data_source.dart';
import '../location/geo_point.dart';
import '../services/local_storage/app_shared_preferences.dart';
import 'delivery_location_repository.dart';
import 'zone_remote_data_source.dart';
import 'zone_repository.dart';

class ZoneRepositoryImpl implements ZoneRepository, DeliveryLocationRepository {
  final ZoneRemoteDataSource remote;
  final DeviceLocationDataSource location;
  final AppSharedPreferences preferences;

  ZoneRepositoryImpl({
    required this.remote,
    required this.location,
    required this.preferences,
  });

  final StreamController<List<int>> _changes =
      StreamController<List<int>>.broadcast();

  final StreamController<ActiveDeliveryLocation> _locationChanges =
      StreamController<ActiveDeliveryLocation>.broadcast();

  /// Whether this launch has resolved the zone against the backend. Until
  /// then a saved zone is only a guess — it may be from another city, or a
  /// zone the stores have since moved out of.
  bool _resolved = false;

  /// Whether the last [ensureZoneIds] failed — a screen may be showing that
  /// failure, so the next zone is announced even when it's the same one.
  bool _lastFailed = false;

  /// Whether [ensureZoneIds] served the saved zone unresolved (offline) —
  /// screens may have loaded with it, so its replacement is announced.
  bool _servedSaved = false;

  /// Whether this launch already let a resolution prompt the customer.
  bool _prompted = false;

  ActiveDeliveryLocation? _active;

  /// Screens load categories and stores concurrently; they share one
  /// resolution instead of each hitting the GPS and the network.
  Future<Either<Failure, ActiveDeliveryLocation>>? _picking;

  @override
  List<int> get currentZoneIds => preferences.getZoneIds();

  @override
  Stream<List<int>> get zoneChanges => _changes.stream;

  @override
  ActiveDeliveryLocation? get activeLocation => _active;

  @override
  Stream<ActiveDeliveryLocation> get activeLocationChanges =>
      _locationChanges.stream;

  @override
  Future<Either<Failure, List<int>>> ensureZoneIds() async {
    final List<int> saved = preferences.getZoneIds();
    if (_resolved && saved.isNotEmpty) return Right(saved);
    if (_servesPin(saved)) return Right(saved);
    // The screen asking is waiting on this answer — announcing it too would
    // only reload what's about to load. Unless the saved zone was served
    // meanwhile (offline): what loaded with it may be another zone's.
    final bool announce = _servedSaved;
    // A screen opening on it is worth asking to turn location on, or for
    // access — once a launch, so a customer who said no isn't asked by
    // every screen after.
    final bool interactive = !_prompted;
    _prompted = true;
    final Either<Failure, ActiveDeliveryLocation> result = await _pickShared(
      interactive: interactive,
      announce: announce,
    );
    return result.fold((Failure failure) {
      // Offline or a server error: keep browsing the saved zone, and try
      // resolving again on the next call. Never for "no location" or
      // "outside every zone" — the saved zone may be another city's.
      final bool keepSaved =
          saved.isNotEmpty &&
          failure is! ZoneUnavailableFailure &&
          failure is! LocationFailure &&
          failure is! CacheFailure;
      if (keepSaved) {
        _servedSaved = true;
        return Right(saved);
      }
      _lastFailed = true;
      return Left(failure);
    }, (_) => Right(preferences.getZoneIds()));
  }

  /// A pin the customer picked needs no GPS: its zone — saved when it was
  /// picked — is served at once, and checked again in the background; a
  /// moved zone then reloads the screens through [zoneChanges].
  bool _servesPin(List<int> saved) {
    final BrowsingPin? pin = preferences.getBrowsingPin();
    if (pin == null || saved.isEmpty || _picking != null) return false;
    _resolved = true;
    _setActive(PinnedDeliveryLocation(pin.point, label: pin.label));
    unawaited(
      refresh().then((Either<Failure, ActiveDeliveryLocation> result) {
        // Couldn't check (offline): check again on the next call.
        if (result.isLeft()) _resolved = false;
      }),
    );
    return true;
  }

  @override
  Future<Either<Failure, ActiveDeliveryLocation>> useCurrentLocation() =>
      _switchTo(null);

  @override
  Future<Either<Failure, ActiveDeliveryLocation>> usePin(
    GeoPoint point, {
    String? label,
  }) => _switchTo((point: point, label: label));

  @override
  Future<Either<Failure, ActiveDeliveryLocation>?> turnOnLocation() async {
    if (location.canAskToEnableService) return useCurrentLocation();
    await location.openSettingsFor(LocationFailureReason.serviceDisabled);
    return null;
  }

  @override
  Future<Either<Failure, ActiveDeliveryLocation>> refresh() async {
    // A resolution already running may have read the old choice.
    await _picking;
    return _pickShared(interactive: false, announce: true);
  }

  /// Stores the choice and resolves it; a choice that can't be resolved is
  /// undone, so the selector and the catalog keep agreeing.
  Future<Either<Failure, ActiveDeliveryLocation>> _switchTo(
    BrowsingPin? pin,
  ) async {
    await _picking;
    final BrowsingPin? before = preferences.getBrowsingPin();
    try {
      await _storeChoice(pin);
    } catch (_) {
      return const Left(CacheFailure());
    }
    // One started meanwhile read the old choice.
    await _picking;
    // The customer picked it: browsing from the live location may ask to
    // turn location on.
    final Either<Failure, ActiveDeliveryLocation> result = await _pickShared(
      interactive: pin == null,
      announce: true,
    );
    if (result.isLeft()) {
      try {
        await _storeChoice(before);
      } catch (_) {
        // The next launch resolves the stored choice instead — still valid.
      }
    }
    return result;
  }

  Future<void> _storeChoice(BrowsingPin? pin) => pin == null
      ? preferences.removeBrowsingPin()
      : preferences.saveBrowsingPin(pin);

  /// Concurrent callers share the running resolution, whatever it was
  /// asked to do.
  Future<Either<Failure, ActiveDeliveryLocation>> _pickShared({
    required bool interactive,
    required bool announce,
  }) => _picking ??= safeApiCall(
    () => _pick(interactive: interactive, announce: announce),
  ).whenComplete(() => _picking = null);

  /// The picked pin, else the live location. Throws [LocationException]
  /// when there's no pin and no fix, [_NoZoneException] when outside every
  /// zone.
  ///
  /// [interactive] may prompt the customer (turn location on, allow
  /// access); [announce] reports a new zone through [zoneChanges].
  Future<ActiveDeliveryLocation> _pick({
    required bool interactive,
    required bool announce,
  }) async {
    final BrowsingPin? pin = preferences.getBrowsingPin();
    if (pin != null) {
      // A pin never waits on the GPS.
      return _use(
        await _zonesAt(pin.point),
        PinnedDeliveryLocation(pin.point, label: pin.label),
        announce: announce,
      );
    }
    final (GeoPoint? point, LocationException? noFix) = await _fix(
      interactive: interactive,
    );
    if (point == null) throw noFix!;
    return _use(
      await _zonesAt(point),
      const LiveDeliveryLocation(),
      announce: announce,
    );
  }

  Future<List<int>> _zonesAt(GeoPoint point) async {
    try {
      return await remote.zoneIdsAt(point);
    } on NotFoundException catch (e) {
      throw _NoZoneException(message: e.message);
    }
  }

  /// A coarse fix — enough for a zone, and the fastest. Only [interactive]
  /// reads may ask to turn location on or for access; with services off
  /// the device answers at once, without waiting for a fix.
  Future<(GeoPoint?, LocationException?)> _fix({
    required bool interactive,
  }) async {
    try {
      final GeoPoint point = await location.getCurrentLocation(
        askToEnableService: interactive,
        requestPermission: interactive,
        coarse: true,
      );
      return (point, null);
    } on LocationException catch (e) {
      return (null, e);
    }
  }

  Future<ActiveDeliveryLocation> _use(
    List<int> zoneIds,
    ActiveDeliveryLocation active, {
    required bool announce,
  }) async {
    // Fatal: the interceptor reads the zone from storage, so an unsaved zone
    // would send the caller's request without its `zoneId` header.
    try {
      await _save(zoneIds, announce: announce);
    } catch (_) {
      throw const CacheException();
    }
    _resolved = true;
    _servedSaved = false;
    _setActive(active);
    return active;
  }

  void _setActive(ActiveDeliveryLocation active) {
    if (active == _active) return;
    _active = active;
    _locationChanges.add(active);
  }

  /// Stores [zoneIds]; when [announce], says so if it replaces a different
  /// zone or follows a failure. A first zone isn't announced otherwise:
  /// nothing could load before it existed. Unannounced, a failure stays
  /// owed — a screen elsewhere may still be showing it.
  Future<void> _save(List<int> zoneIds, {required bool announce}) async {
    final List<int> before = preferences.getZoneIds();
    await preferences.saveZoneIds(zoneIds);
    if (!announce) return;
    final bool replaced =
        before.isNotEmpty && before.join(',') != zoneIds.join(',');
    if (replaced || _lastFailed) {
      _changes.add(List<int>.unmodifiable(zoneIds));
    }
    _lastFailed = false;
  }
}

class _NoZoneException extends AppException {
  @override
  final String? message;

  const _NoZoneException({this.message});

  @override
  Failure toFailure() => ZoneUnavailableFailure(message: message);
}
