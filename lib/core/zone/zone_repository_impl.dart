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
    // A screen is opening on it: worth asking to turn location on.
    final Either<Failure, ActiveDeliveryLocation> result = await _pickShared(
      askToEnableService: true,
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
      if (keepSaved) return Right(saved);
      _lastFailed = true;
      return Left(failure);
    }, (_) => Right(preferences.getZoneIds()));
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
    return _pickShared(askToEnableService: false);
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
      askToEnableService: addressId == null,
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
    required bool askToEnableService,
  }) => _picking ??= safeApiCall(
    () => _pick(askToEnableService: askToEnableService),
  ).whenComplete(() => _picking = null);

  /// The chosen address, else the live location, else — services off and
  /// not turned on, or access denied — the most recent address. Throws
  /// [LocationException] when there's neither a location nor an address,
  /// [_NoZoneException] when outside every zone.
  Future<ActiveDeliveryLocation> _pick({
    required bool askToEnableService,
  }) async {
    final List<AddressZone> addresses = await _addressZonesOrNone();

    final int? chosenId = preferences.getDeliveryAddressId();
    if (chosenId != null) {
      for (final AddressZone a in addresses) {
        if (a.addressId == chosenId) {
          return _use(<int>[a.zoneId], ChosenAddressLocation(chosenId));
        }
      }
      // Deleted since it was picked: back to the live location.
      await preferences.removeDeliveryAddressId();
    }

    final GeoPoint point;
    try {
      point = await location.getCurrentLocation(
        askToEnableService: askToEnableService,
      );
    } on LocationException catch (e) {
      final AddressZone? recent = _mostRecent(addresses);
      if (recent == null) rethrow;
      return _use(<int>[
        recent.zoneId,
      ], FallbackAddressLocation(recent.addressId, e.reason));
    }
    final List<int> zoneIds;
    try {
      zoneIds = await remote.zoneIdsAt(point);
    } on NotFoundException catch (e) {
      throw _NoZoneException(message: e.message);
    }
    return _use(zoneIds, const LiveDeliveryLocation());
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
    ActiveDeliveryLocation active,
  ) async {
    // Fatal: the interceptor reads the zone from storage, so an unsaved zone
    // would send the caller's request without its `zoneId` header.
    try {
      await _save(zoneIds);
    } catch (_) {
      throw const CacheException();
    }
    _resolved = true;
    if (active != _active) {
      _active = active;
      _locationChanges.add(active);
    }
    return active;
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

  /// Stores [zoneIds], announcing it when it replaces a different zone or
  /// follows a failure. A first zone isn't announced otherwise: nothing
  /// could load before it existed.
  Future<void> _save(List<int> zoneIds) async {
    final List<int> before = preferences.getZoneIds();
    await preferences.saveZoneIds(zoneIds);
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
