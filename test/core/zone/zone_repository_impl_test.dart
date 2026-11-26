import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/api/api_endpoints.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/delivery_location.dart';
import 'package:ssm/core/location/device_location_data_source.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/services/local_storage/app_shared_preferences.dart';
import 'package:ssm/core/zone/zone_remote_data_source.dart';
import 'package:ssm/core/zone/zone_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_dio_consumer.dart';

class _FakeZoneRemote implements ZoneRemoteDataSource {
  List<AddressZone> addresses = const <AddressZone>[];
  List<int> zonesHere = const <int>[];
  Object? error;
  Object? zoneHereError;

  /// When set, [addressZones] waits on it — lets a test hold the
  /// resolution open to issue a concurrent call.
  Completer<void>? gate;

  int addressCalls = 0;
  GeoPoint? askedAt;

  @override
  Future<List<AddressZone>> addressZones() async {
    addressCalls++;
    await gate?.future;
    if (error case final Object e) throw e;
    return addresses;
  }

  @override
  Future<List<int>> zoneIdsAt(GeoPoint point) async {
    askedAt = point;
    if (zoneHereError case final Object e) throw e;
    return zonesHere;
  }
}

class _FakeLocation implements DeviceLocationDataSource {
  /// Null means no fix — [reason] says why.
  GeoPoint? point;
  LocationFailureReason reason = LocationFailureReason.permissionDenied;

  /// Location services off: [serviceDisabled] unless the in-app prompt is
  /// allowed, available, and the customer accepts it ([turnsOnWhenAsked]).
  bool serviceOff = false;
  bool turnsOnWhenAsked = false;

  @override
  bool canAskToEnableService = true;

  int calls = 0;

  /// [getCurrentLocation]'s `askToEnableService`, per call.
  final List<bool> asked = <bool>[];

  /// [getCurrentLocation]'s `requestPermission` and `coarse`, per call.
  final List<bool> permissionRequested = <bool>[];
  final List<bool> coarse = <bool>[];
  final List<LocationFailureReason> settingsOpened = <LocationFailureReason>[];

  @override
  Future<GeoPoint> getCurrentLocation({
    bool askToEnableService = false,
    bool requestPermission = true,
    bool coarse = false,
  }) async {
    calls++;
    asked.add(askToEnableService);
    permissionRequested.add(requestPermission);
    this.coarse.add(coarse);
    if (serviceOff) {
      if (askToEnableService && canAskToEnableService && turnsOnWhenAsked) {
        serviceOff = false;
      } else {
        throw const LocationException(
          reason: LocationFailureReason.serviceDisabled,
        );
      }
    }
    return point ?? (throw LocationException(reason: reason));
  }

  @override
  Future<bool> openSettingsFor(LocationFailureReason reason) async {
    settingsOpened.add(reason);
    return true;
  }
}

/// Storage that refuses to save a zone.
class _FailingPreferences extends AppSharedPreferencesImpl {
  _FailingPreferences({required super.instance});

  @override
  Future<bool> saveZoneIds(List<int> ids) async => throw Exception('disk full');
}

const GeoPoint _riyadh = GeoPoint(latitude: 24.7136, longitude: 46.6753);

/// An Egyptian address and a newer Saudi one, in different zones.
const AddressZone _cairoHome = (addressId: 3, zoneId: 2);
const AddressZone _riyadhHome = (addressId: 9, zoneId: 8);

void main() {
  late _FakeZoneRemote remote;
  late _FakeLocation location;
  late AppSharedPreferences preferences;
  late ZoneRepositoryImpl repository;

  Future<void> setUpWith(Map<String, Object> stored) async {
    SharedPreferences.setMockInitialValues(stored);
    preferences = AppSharedPreferencesImpl(
      instance: await SharedPreferences.getInstance(),
    );
    remote = _FakeZoneRemote();
    location = _FakeLocation();
    repository = ZoneRepositoryImpl(
      remote: remote,
      location: location,
      preferences: preferences,
    );
  }

  List<int> zoneOf(Either<Failure, List<int>> result) =>
      result.getOrElse(() => <int>[]);

  group('ensureZoneIds', () {
    test('replaces a stale saved zone on the first call of a launch', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['7'],
      });
      location.point = _riyadh;
      remote.zonesHere = <int>[8];

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(preferences.getZoneIds(), <int>[8]);
    });

    test('later calls of the launch use the saved zone', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      await repository.ensureZoneIds();

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(remote.addressCalls, 1);
      expect(location.calls, 1);
    });

    // The live bug: in Riyadh with an old Cairo address saved, the catalog
    // came from the Cairo zone because addresses beat the live location.
    test('the live location wins over saved addresses — even a saved zone '
        'matching one of them', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['2'],
      });
      remote
        ..addresses = <AddressZone>[_cairoHome, _riyadhHome]
        ..zonesHere = <int>[5];
      location.point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[5]);
      expect(remote.askedAt, _riyadh);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('an address the customer chose wins over the live location', () async {
      await setUpWith(<String, Object>{'deliveryAddressId': 3});
      remote.addresses = <AddressZone>[_cairoHome, _riyadhHome];
      location.point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[2]);
      expect(location.calls, 0);
      expect(repository.activeLocation, const ChosenAddressLocation(3));
    });

    test('a chosen address that was deleted falls back to the live location '
        'and is forgotten', () async {
      await setUpWith(<String, Object>{'deliveryAddressId': 3});
      remote
        ..addresses = <AddressZone>[_riyadhHome]
        ..zonesHere = <int>[8];
      location.point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(preferences.getDeliveryAddressId(), isNull);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('without a location fix, uses the most recent saved address and '
        'says why', () async {
      await setUpWith(<String, Object>{});
      // Listed oldest-last on purpose: the id decides, not the order.
      remote.addresses = <AddressZone>[_cairoHome, _riyadhHome];
      location.reason = LocationFailureReason.unavailable;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(
        repository.activeLocation,
        const FallbackAddressLocation(9, LocationFailureReason.unavailable),
      );
    });

    test('without a location fix or an address, is a LocationFailure — '
        'never a saved zone from elsewhere', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['2'],
      });
      location.reason = LocationFailureReason.deniedForever;

      expect(
        await repository.ensureZoneIds(),
        const Left<Failure, List<int>>(
          LocationFailure(reason: LocationFailureReason.deniedForever),
        ),
      );
    });

    test('outside every zone is a ZoneUnavailableFailure', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zoneHereError = const NotFoundException(
        message: 'Service not available in this area',
      );

      expect(
        await repository.ensureZoneIds(),
        const Left<Failure, List<int>>(
          ZoneUnavailableFailure(message: 'Service not available in this area'),
        ),
      );
      expect(preferences.getZoneIds(), isEmpty);
    });

    test(
      'offline, keeps the saved zone and resolves on the next call',
      () async {
        await setUpWith(<String, Object>{
          'zoneIds': <String>['3'],
        });
        remote.error = const InternetConnectionException(message: 'offline');

        expect(zoneOf(await repository.ensureZoneIds()), <int>[3]);

        remote
          ..error = null
          ..zonesHere = <int>[4];
        location.point = _riyadh;
        expect(zoneOf(await repository.ensureZoneIds()), <int>[4]);
      },
    );

    test('a guest (address list answers 401) resolves the zone by location '
        'instead of failing Home with Unauthenticated', () async {
      await setUpWith(<String, Object>{});
      remote
        ..error = const UnauthorizedException(message: 'Unauthenticated.')
        ..zonesHere = <int>[8];
      location.point = _riyadh;

      final Either<Failure, List<int>> result = await repository
          .ensureZoneIds();

      expect(result.isRight(), isTrue, reason: '$result');
      expect(zoneOf(result), <int>[8]);
    });

    test('without a saved zone, a network error is a failure', () async {
      await setUpWith(<String, Object>{});
      remote.error = const InternetConnectionException(message: 'offline');

      expect(
        await repository.ensureZoneIds(),
        const Left<Failure, List<int>>(NetworkFailure(message: 'offline')),
      );
      expect(preferences.getZoneIds(), isEmpty);
    });

    test('concurrent calls share one resolution', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote
        ..zonesHere = <int>[4]
        ..gate = Completer<void>();

      final Future<Either<Failure, List<int>>> first = repository
          .ensureZoneIds();
      final Future<Either<Failure, List<int>>> second = repository
          .ensureZoneIds();
      remote.gate!.complete();

      expect(zoneOf(await first), <int>[4]);
      expect(zoneOf(await second), <int>[4]);
      expect(remote.addressCalls, 1);
    });
  });

  group('speed', () {
    test('a chosen address with its saved zone is served at once — no '
        'GPS, no waiting on the address list', () async {
      await setUpWith(<String, Object>{
        'deliveryAddressId': 3,
        'zoneIds': <String>['2'],
      });
      remote
        ..addresses = <AddressZone>[_cairoHome]
        ..gate = Completer<void>(); // The address list hangs.

      expect(zoneOf(await repository.ensureZoneIds()), <int>[2]);
      expect(repository.activeLocation, const ChosenAddressLocation(3));
      expect(location.calls, 0);

      remote.gate!.complete();
      await pumpEventQueue();
      expect(remote.addressCalls, 1, reason: 'checked in the background');
    });

    test('the background check of a chosen address that was deleted moves '
        'to the live location and announces it', () async {
      await setUpWith(<String, Object>{
        'deliveryAddressId': 3,
        'zoneIds': <String>['2'],
      });
      remote.zonesHere = <int>[8];
      location.point = _riyadh;
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);

      expect(zoneOf(await repository.ensureZoneIds()), <int>[2]);
      await pumpEventQueue();

      expect(changes, <List<int>>[
        <int>[8],
      ]);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('with a fix, the live location never waits on the address '
        'list', () async {
      await setUpWith(<String, Object>{});
      remote
        ..zonesHere = <int>[8]
        ..gate = Completer<void>(); // The address list hangs.
      location.point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(remote.addressCalls, 1, reason: 'fetched alongside the fix');
    });

    test('with a fix, an address list that fails (offline) does not fail '
        'the live location', () async {
      await setUpWith(<String, Object>{});
      remote
        ..zonesHere = <int>[8]
        ..error = const InternetConnectionException(message: 'offline');
      location.point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
    });

    test('zone resolution reads a coarse fix', () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[8];
      location.point = _riyadh;

      await repository.ensureZoneIds();

      expect(location.coarse, <bool>[true]);
    });

    test('only the first resolution of a launch may prompt — a customer '
        'who said no is not asked by every screen', () async {
      await setUpWith(<String, Object>{});
      location.serviceOff = true;

      await repository.ensureZoneIds();
      await repository.ensureZoneIds();

      expect(location.asked, <bool>[true, false]);
      expect(location.permissionRequested, <bool>[true, false]);
    });
  });

  group('location services off', () {
    test(
      'asks to turn them on; turned on, browses the live location',
      () async {
        await setUpWith(<String, Object>{});
        remote
          ..addresses = <AddressZone>[_riyadhHome]
          ..zonesHere = <int>[5];
        location
          ..serviceOff = true
          ..turnsOnWhenAsked = true
          ..point = _riyadh;

        expect(zoneOf(await repository.ensureZoneIds()), <int>[5]);
        expect(location.asked, <bool>[true]);
        expect(repository.activeLocation, const LiveDeliveryLocation());
      },
    );

    test('declined, falls back to the most recent saved address', () async {
      await setUpWith(<String, Object>{});
      remote.addresses = <AddressZone>[_cairoHome, _riyadhHome];
      location
        ..serviceOff = true
        ..point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(location.asked, <bool>[true]);
      expect(
        repository.activeLocation,
        const FallbackAddressLocation(9, LocationFailureReason.serviceDisabled),
      );
    });

    test('declined without a saved address, is a serviceDisabled '
        'LocationFailure', () async {
      await setUpWith(<String, Object>{});
      location.serviceOff = true;

      expect(
        await repository.ensureZoneIds(),
        const Left<Failure, List<int>>(
          LocationFailure(reason: LocationFailureReason.serviceDisabled),
        ),
      );
    });

    test('a background refresh never asks', () async {
      await setUpWith(<String, Object>{});
      remote.addresses = <AddressZone>[_riyadhHome];
      location.serviceOff = true;
      await repository.ensureZoneIds();

      await repository.refresh();

      expect(location.asked, <bool>[true, false]);
    });

    test('turnOnLocation asks in-app where it can, and browses the live '
        'location once on', () async {
      await setUpWith(<String, Object>{});
      remote
        ..addresses = <AddressZone>[_riyadhHome]
        ..zonesHere = <int>[5];
      location.serviceOff = true;
      await repository.ensureZoneIds(); // Declined at launch.
      location
        ..turnsOnWhenAsked = true
        ..point = _riyadh;

      final Either<Failure, ActiveDeliveryLocation>? result = await repository
          .turnOnLocation();

      expect(
        result,
        const Right<Failure, ActiveDeliveryLocation>(LiveDeliveryLocation()),
      );
      expect(repository.currentZoneIds, <int>[5]);
      expect(location.settingsOpened, isEmpty);
    });

    test('turnOnLocation opens the settings where there is no in-app '
        'prompt; the refresh on return browses the live location', () async {
      await setUpWith(<String, Object>{});
      remote
        ..addresses = <AddressZone>[_riyadhHome]
        ..zonesHere = <int>[5];
      location
        ..serviceOff = true
        ..canAskToEnableService = false;
      await repository.ensureZoneIds();

      expect(await repository.turnOnLocation(), isNull);
      expect(location.settingsOpened, <LocationFailureReason>[
        LocationFailureReason.serviceDisabled,
      ]);

      location
        ..serviceOff = false
        ..point = _riyadh;
      await repository.refresh();

      expect(repository.activeLocation, const LiveDeliveryLocation());
      expect(repository.currentZoneIds, <int>[5]);
    });
  });

  group('location access denied', () {
    test('falls back to the most recent saved address', () async {
      await setUpWith(<String, Object>{});
      remote.addresses = <AddressZone>[_riyadhHome, _cairoHome];
      location.reason = LocationFailureReason.permissionDenied;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(
        repository.activeLocation,
        const FallbackAddressLocation(
          9,
          LocationFailureReason.permissionDenied,
        ),
      );
    });

    test('denied forever falls back the same way', () async {
      await setUpWith(<String, Object>{});
      remote.addresses = <AddressZone>[_riyadhHome];
      location.reason = LocationFailureReason.deniedForever;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(
        repository.activeLocation,
        const FallbackAddressLocation(9, LocationFailureReason.deniedForever),
      );
    });

    test('without a saved address, is a permissionDenied LocationFailure — '
        'the customer is asked to pick or add one', () async {
      await setUpWith(<String, Object>{});
      location.reason = LocationFailureReason.permissionDenied;

      expect(
        await repository.ensureZoneIds(),
        const Left<Failure, List<int>>(
          LocationFailure(reason: LocationFailureReason.permissionDenied),
        ),
      );
    });
  });

  group('choosing the delivery location', () {
    test('useAddress stores the choice and switches to its zone', () async {
      await setUpWith(<String, Object>{});
      remote
        ..addresses = <AddressZone>[_cairoHome]
        ..zonesHere = <int>[8];
      location.point = _riyadh;
      await repository.ensureZoneIds();

      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .useAddress(3);

      expect(
        result,
        const Right<Failure, ActiveDeliveryLocation>(ChosenAddressLocation(3)),
      );
      expect(preferences.getDeliveryAddressId(), 3);
      expect(repository.currentZoneIds, <int>[2]);
    });

    test('useCurrentLocation forgets the chosen address', () async {
      await setUpWith(<String, Object>{'deliveryAddressId': 3});
      remote
        ..addresses = <AddressZone>[_cairoHome]
        ..zonesHere = <int>[8];
      location.point = _riyadh;
      await repository.ensureZoneIds();

      await repository.useCurrentLocation();

      expect(preferences.getDeliveryAddressId(), isNull);
      expect(repository.currentZoneIds, <int>[8]);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('a switch that cannot be resolved is undone', () async {
      await setUpWith(<String, Object>{'deliveryAddressId': 3});
      remote.addresses = <AddressZone>[_cairoHome];
      await repository.ensureZoneIds();
      location.point = _riyadh;
      remote.zoneHereError = const NotFoundException(message: 'Out of zone');

      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .useCurrentLocation();

      expect(
        result,
        const Left<Failure, ActiveDeliveryLocation>(
          ZoneUnavailableFailure(message: 'Out of zone'),
        ),
      );
      expect(preferences.getDeliveryAddressId(), 3);
      expect(repository.currentZoneIds, <int>[2]);
      expect(repository.activeLocation, const ChosenAddressLocation(3));
    });

    test('refresh re-reads the location after the launch resolved', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      await repository.ensureZoneIds();

      remote.zonesHere = <int>[5];
      await repository.refresh();

      expect(location.calls, 2);
      expect(repository.currentZoneIds, <int>[5]);
    });

    test('useCurrentLocation may ask to turn location on; useAddress never '
        'reads the location', () async {
      await setUpWith(<String, Object>{});
      remote
        ..addresses = <AddressZone>[_cairoHome]
        ..zonesHere = <int>[8];
      location.point = _riyadh;

      await repository.useAddress(3);
      expect(location.asked, isEmpty);

      await repository.useCurrentLocation();
      expect(location.asked, <bool>[true]);
    });
  });

  group('zoneChanges', () {
    test('announces a zone that replaces a different one', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);

      await repository.ensureZoneIds();
      remote.zonesHere = <int>[9];
      await repository.refresh();
      await pumpEventQueue();

      expect(changes, <List<int>>[
        <int>[9],
      ]);
    });

    // Announcing it reloaded the screen that was loading on this very
    // answer — every catalog fetched twice.
    test('the launch resolution replacing a stale saved zone is not '
        'announced — the screen asking is waiting on it', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['7'],
      });
      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      await pumpEventQueue();

      expect(changes, isEmpty);
    });

    test('a retry succeeding after a failure is not announced — the '
        'retrying screen gets it', () async {
      await setUpWith(<String, Object>{});
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);
      await repository.ensureZoneIds(); // No location, no address.

      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      await repository.ensureZoneIds();
      await pumpEventQueue();

      expect(changes, isEmpty);
    });

    test('a replacement after the saved zone was served offline is '
        'announced — screens may have loaded with it', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['7'],
      });
      remote.error = const InternetConnectionException(message: 'offline');
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);
      await repository.ensureZoneIds(); // Served 7, unresolved.

      remote
        ..error = null
        ..zonesHere = <int>[8];
      location.point = _riyadh;
      await repository.ensureZoneIds();
      await pumpEventQueue();

      expect(changes, <List<int>>[
        <int>[8],
      ]);
    });

    test('is quiet for the first zone and for the same zone again', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zonesHere = <int>[2];
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);

      await repository.ensureZoneIds();
      await repository.refresh();
      await pumpEventQueue();

      expect(changes, isEmpty);
    });

    test('announces the zone that follows a failure, even the same one — '
        'a screen may be showing the failure', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['8'],
      });
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);
      await repository.ensureZoneIds(); // No location, no address.

      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      await repository.refresh();
      await pumpEventQueue();

      expect(changes, <List<int>>[
        <int>[8],
      ]);
    });
  });

  test('activeLocationChanges follows a switch within the same zone', () async {
    await setUpWith(<String, Object>{});
    remote
      ..addresses = <AddressZone>[_riyadhHome]
      ..zonesHere = <int>[8];
    location.point = _riyadh;
    final List<ActiveDeliveryLocation> changes = <ActiveDeliveryLocation>[];
    repository.activeLocationChanges.listen(changes.add);

    await repository.ensureZoneIds();
    await repository.useAddress(9);
    await pumpEventQueue();

    expect(changes, const <ActiveDeliveryLocation>[
      LiveDeliveryLocation(),
      ChosenAddressLocation(9),
    ]);
  });

  test('a zone that cannot be stored is a CacheFailure', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    remote = _FakeZoneRemote()..zonesHere = <int>[2];
    repository = ZoneRepositoryImpl(
      remote: remote,
      location: _FakeLocation()..point = _riyadh,
      preferences: _FailingPreferences(
        instance: await SharedPreferences.getInstance(),
      ),
    );

    expect(
      await repository.ensureZoneIds(),
      const Left<Failure, List<int>>(CacheFailure()),
    );
  });

  group('ZoneRemoteDataSourceImpl', () {
    test('address zones come in order, skipping unusable ones', () async {
      final FakeDioConsumer consumer = FakeDioConsumer(
        response: <String, dynamic>{
          'addresses': <dynamic>[
            <String, dynamic>{'id': 9, 'zone_id': 8},
            <String, dynamic>{'id': '3', 'zone_id': '7'},
            <String, dynamic>{'id': 4, 'zone_id': null},
            <String, dynamic>{'zone_id': 1},
          ],
        },
      );

      expect(
        await ZoneRemoteDataSourceImpl(consumer: consumer).addressZones(),
        const <AddressZone>[
          (addressId: 9, zoneId: 8),
          (addressId: 3, zoneId: 7),
        ],
      );
      expect(consumer.lastPath, ApiEndpoints.addressList);
    });

    test('the zone at a point is read from its JSON-encoded string', () async {
      final FakeDioConsumer consumer = FakeDioConsumer(
        response: <String, dynamic>{'zone_id': '[8]', 'zone_data': <dynamic>[]},
      );

      expect(
        await ZoneRemoteDataSourceImpl(consumer: consumer).zoneIdsAt(_riyadh),
        <int>[8],
      );
      expect(consumer.lastPath, ApiEndpoints.zoneAt);
      expect(consumer.lastQuery, <String, dynamic>{
        'lat': 24.7136,
        'lng': 46.6753,
      });
    });

    test('a zone lookup without an id throws ServerException', () async {
      final FakeDioConsumer consumer = FakeDioConsumer(
        response: <String, dynamic>{'zone_id': '[]'},
      );

      expect(
        () => ZoneRemoteDataSourceImpl(consumer: consumer).zoneIdsAt(_riyadh),
        throwsA(isA<ServerException>()),
      );
    });
  });
}
