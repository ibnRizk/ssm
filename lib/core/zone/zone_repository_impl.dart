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
    if (_servesChosenAddress(saved)) return Right(saved);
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

  /// An address the customer chose needs no GPS: its zone — saved when it
  /// was chosen — is served at once, and checked against the address list
  /// in the background; a deleted address or a moved zone then reloads
  /// the screens through [zoneChanges].
  bool _servesChosenAddress(List<int> saved) {
    final int? chosenId = preferences.getDeliveryAddressId();
    if (chosenId == null || saved.isEmpty || _picking != null) return false;
    _resolved = true;
    _setActive(ChosenAddressLocation(chosenId));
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
  Future<Either<Failure, ActiveDeliveryLocation>> useAddress(int addressId) =>
      _switchTo(addressId);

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
    int? addressId,
  ) async {
    await _picking;
    final int? before = preferences.getDeliveryAddressId();
    try {
      await _storeChoice(addressId);
    } catch (_) {
      return const Left(CacheFailure());
    }
    // One started meanwhile read the old choice.
    await _picking;
    // The customer picked it: browsing from the live location may ask to
    // turn location on.
    final Either<Failure, ActiveDeliveryLocation> result = await _pickShared(
      interactive: addressId == null,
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

  Future<void> _storeChoice(int? addressId) => addressId == null
      ? preferences.removeDeliveryAddressId()
      : preferences.saveDeliveryAddressId(addressId);

  /// Concurrent callers share the running resolution, whatever it was
  /// asked to do.
  Future<Either<Failure, ActiveDeliveryLocation>> _pickShared({
    required bool interactive,
    required bool announce,
  }) => _picking ??= safeApiCall(
    () => _pick(interactive: interactive, announce: announce),
  ).whenComplete(() => _picking = null);

  /// The chosen address, else the live location, else — services off and
  /// not turned on, or access denied — the most recent address. Throws
  /// [LocationException] when there's neither a location nor an address,
  /// [_NoZoneException] when outside every zone.
  ///
  /// [interactive] may prompt the customer (turn location on, allow
  /// access); [announce] reports a new zone through [zoneChanges].
  Future<ActiveDeliveryLocation> _pick({
    required bool interactive,
    required bool announce,
  }) async {
    final int? chosenId = preferences.getDeliveryAddressId();
    if (chosenId == null) {
      // Both at once: the fix decides, the addresses only matter without
      // one — no waiting on the network before the GPS, or the other way.
      return _pickLive(
        _addressZonesOrNone(),
        interactive: interactive,
        announce: announce,
      );
    }

    // A chosen address never waits on the GPS.
    final List<AddressZone> addresses = await _addressZonesOrNone();
    for (final AddressZone a in addresses) {
      if (a.addressId == chosenId) {
        return _use(
          <int>[a.zoneId],
          ChosenAddressLocation(chosenId),
          announce: announce,
        );
      }
    }
    // Deleted since it was picked: back to the live location.
    await preferences.removeDeliveryAddressId();
    return _pickLive(
      Future<List<AddressZone>>.value(addresses),
      interactive: interactive,
      announce: announce,
    );
  }

  Future<ActiveDeliveryLocation> _pickLive(
    Future<List<AddressZone>> addresses, {
    required bool interactive,
    required bool announce,
  }) async {
    // It may fail (offline) while the fix is read, before anything awaits
    // it — that's not unhandled: it's awaited below when it matters.
    addresses.ignore();
    final (GeoPoint? point, LocationException? noFix) = await _fix(
      interactive: interactive,
    );
    if (point == null) {
      final AddressZone? recent = _mostRecent(await addresses);
      if (recent == null) throw noFix!;
      return _use(
        <int>[recent.zoneId],
        FallbackAddressLocation(recent.addressId, noFix!.reason),
        announce: announce,
      );
    }
    // With a fix the addresses aren't needed — nor their failure.
    final List<int> zoneIds;
    try {
      zoneIds = await remote.zoneIdsAt(point);
    } on NotFoundException catch (e) {
      throw _NoZoneException(message: e.message);
    }
    return _use(zoneIds, const LiveDeliveryLocation(), announce: announce);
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

  /// Ids grow with each address saved, so the highest is the newest —
  /// whatever order the backend lists them in.
  static AddressZone? _mostRecent(List<AddressZone> addresses) =>
      addresses.isEmpty
      ? null
      : addresses.reduce(
          (AddressZone a, AddressZone b) => a.addressId >= b.addressId ? a : b,
        );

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

  /// Saved addresses need an account: a guest's 401 just means "no
  /// addresses", so the zone comes from the location instead — the catalog
  /// itself is public.
  Future<List<AddressZone>> _addressZonesOrNone() async {
    try {
      return await remote.addressZones();
    } on UnauthorizedException {
      return const <AddressZone>[];
    }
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
