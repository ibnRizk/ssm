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
  List<int> zonesHere = const <int>[];

  /// Error thrown by [zoneIdsAt] when set — covers both network errors and
  /// zone-not-found ([NotFoundException]).
  Object? error;

  /// When set, [zoneIdsAt] waits on it — lets a test hold the resolution
  /// open to issue a concurrent call.
  Completer<void>? gate;

  int zoneIdsCalls = 0;
  GeoPoint? askedAt;

  @override
  Future<List<int>> zoneIdsAt(GeoPoint point) async {
    zoneIdsCalls++;
    askedAt = point;
    await gate?.future;
    if (error case final Object e) throw e;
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
const GeoPoint _outOfZone = GeoPoint(latitude: 0.0, longitude: 0.0);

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
      expect(location.calls, 1);
      expect(remote.zoneIdsCalls, 1);
    });

    test('without a location fix and no pin is a LocationFailure — '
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
      remote.error = const NotFoundException(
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

    test('offline keeps the saved zone and resolves on the next call', () async {
      await setUpWith(<String, Object>{
        'zoneIds': <String>['3'],
      });
      location.point = _riyadh;
      remote.error = const InternetConnectionException(message: 'offline');

      expect(zoneOf(await repository.ensureZoneIds()), <int>[3]);

      remote
        ..error = null
        ..zonesHere = <int>[4];
      expect(zoneOf(await repository.ensureZoneIds()), <int>[4]);
    });

    test('without a saved zone, a network error is a failure', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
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
      expect(remote.zoneIdsCalls, 1);
    });
  });

  group('pin', () {
    test('usePin resolves zone at the pin, reads no GPS, stores pin, '
        'and sets active to PinnedDeliveryLocation', () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[5];

      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .usePin(_riyadh, label: 'Riyadh center');

      expect(
        result,
        const Right<Failure, ActiveDeliveryLocation>(
          PinnedDeliveryLocation(_riyadh, label: 'Riyadh center'),
        ),
      );
      expect(location.calls, 0);
      expect(remote.askedAt, _riyadh);
      final BrowsingPin? pin = preferences.getBrowsingPin();
      expect(pin?.point, _riyadh);
      expect(pin?.label, 'Riyadh center');
      expect(repository.activeLocation,
          const PinnedDeliveryLocation(_riyadh, label: 'Riyadh center'));
      expect(repository.currentZoneIds, <int>[5]);
    });

    test('pin outside every zone is a ZoneUnavailableFailure, '
        'previous choice is restored', () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      await repository.ensureZoneIds(); // establish live location

      remote.error = const NotFoundException(message: 'No coverage');

      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .usePin(_outOfZone);

      expect(
        result,
        const Left<Failure, ActiveDeliveryLocation>(
          ZoneUnavailableFailure(message: 'No coverage'),
        ),
      );
      expect(preferences.getBrowsingPin(), isNull); // restored: no pin
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('a stored pin is served from saved zones at once without GPS',
        () async {
      await setUpWith(<String, Object>{
        'browsingPin': <String>['24.7136', '46.6753', ''],
        'zoneIds': <String>['8'],
      });
      remote.zonesHere = <int>[8];

      expect(zoneOf(await repository.ensureZoneIds()), <int>[8]);
      expect(location.calls, 0);
      expect(
        repository.activeLocation,
        const PinnedDeliveryLocation(_riyadh),
      );
      await pumpEventQueue(); // let background refresh run
      expect(remote.askedAt, _riyadh);
    });

    test('stored pin background-refreshes and announces when the zone changes',
        () async {
      await setUpWith(<String, Object>{
        'browsingPin': <String>['24.7136', '46.6753', ''],
        'zoneIds': <String>['7'],
      });
      remote.zonesHere = <int>[8];
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);

      await repository.ensureZoneIds();
      await pumpEventQueue();

      expect(changes, <List<int>>[
        <int>[8],
      ]);
      expect(repository.currentZoneIds, <int>[8]);
    });

    test('stored pin background refresh offline marks unresolved for retry',
        () async {
      await setUpWith(<String, Object>{
        'browsingPin': <String>['24.7136', '46.6753', ''],
        'zoneIds': <String>['8'],
      });
      remote.error = const InternetConnectionException(message: 'offline');

      await repository.ensureZoneIds(); // served from saved, fires background
      await pumpEventQueue(); // background refresh fails

      // Not resolved: next call retries the background check
      remote
        ..error = null
        ..zonesHere = <int>[9];
      await repository.ensureZoneIds(); // should re-resolve
      await pumpEventQueue();
      expect(repository.currentZoneIds, <int>[9]);
    });

    test('useCurrentLocation after a pin clears the pin and browses the '
        'live location', () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[5];
      await repository.usePin(_riyadh, label: 'Riyadh');

      remote.zonesHere = <int>[8];
      location.point = _riyadh;
      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .useCurrentLocation();

      expect(
        result,
        const Right<Failure, ActiveDeliveryLocation>(LiveDeliveryLocation()),
      );
      expect(preferences.getBrowsingPin(), isNull);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('a pin switch that cannot be resolved is undone', () async {
      await setUpWith(<String, Object>{
        'browsingPin': <String>['24.7136', '46.6753', 'Riyadh'],
        'zoneIds': <String>['5'],
      });
      remote.zonesHere = <int>[5];
      await repository.ensureZoneIds(); // served from pin

      remote.error = const NotFoundException(message: 'Outside');
      final GeoPoint elsewhere = const GeoPoint(latitude: 10.0, longitude: 10.0);

      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .usePin(elsewhere);

      expect(result.isLeft(), isTrue);
      // Original pin is restored
      final BrowsingPin? pin = preferences.getBrowsingPin();
      expect(pin?.point, _riyadh);
    });
  });

  group('speed', () {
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
    test('asks to turn them on; turned on, browses the live location',
        () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[5];
      location
        ..serviceOff = true
        ..turnsOnWhenAsked = true
        ..point = _riyadh;

      expect(zoneOf(await repository.ensureZoneIds()), <int>[5]);
      expect(location.asked, <bool>[true]);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('declined without a saved pin is a serviceDisabled LocationFailure',
        () async {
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
      location.serviceOff = true;
      await repository.ensureZoneIds();

      await repository.refresh();

      expect(location.asked, <bool>[true, false]);
    });

    test('turnOnLocation asks in-app where it can, and browses the live '
        'location once on', () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[5];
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
      remote.zonesHere = <int>[5];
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
    test('without a saved pin, is a permissionDenied LocationFailure — '
        'the customer is asked to pick on the map', () async {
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
    test('useCurrentLocation forgets the pin and resolves by live location',
        () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[8];
      await repository.usePin(_riyadh, label: 'Riyadh');

      location.point = _riyadh;
      await repository.useCurrentLocation();

      expect(preferences.getBrowsingPin(), isNull);
      expect(repository.currentZoneIds, <int>[8]);
      expect(repository.activeLocation, const LiveDeliveryLocation());
    });

    test('a live-location switch that cannot be resolved is undone', () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[5];
      await repository.usePin(_riyadh, label: 'Riyadh');

      location.point = _outOfZone;
      remote.error = const NotFoundException(message: 'Out of zone');

      final Either<Failure, ActiveDeliveryLocation> result = await repository
          .useCurrentLocation();

      expect(
        result,
        const Left<Failure, ActiveDeliveryLocation>(
          ZoneUnavailableFailure(message: 'Out of zone'),
        ),
      );
      final BrowsingPin? pin = preferences.getBrowsingPin();
      expect(pin?.point, _riyadh); // pin restored
      expect(repository.activeLocation,
          const PinnedDeliveryLocation(_riyadh, label: 'Riyadh'));
    });

    test('refresh re-reads the live location after the launch resolved',
        () async {
      await setUpWith(<String, Object>{});
      location.point = _riyadh;
      remote.zonesHere = <int>[8];
      await repository.ensureZoneIds();

      remote.zonesHere = <int>[5];
      await repository.refresh();

      expect(location.calls, 2);
      expect(repository.currentZoneIds, <int>[5]);
    });

    test('useCurrentLocation may ask to turn location on; '
        'usePin never reads the location', () async {
      await setUpWith(<String, Object>{});
      remote.zonesHere = <int>[8];
      location.point = _riyadh;

      await repository.usePin(_riyadh);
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
      await repository.ensureZoneIds(); // No location, no pin.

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
      location.point = _riyadh;
      remote.error = const InternetConnectionException(message: 'offline');
      final List<List<int>> changes = <List<int>>[];
      repository.zoneChanges.listen(changes.add);
      await repository.ensureZoneIds(); // Served 7, unresolved.

      remote
        ..error = null
        ..zonesHere = <int>[8];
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
      await repository.ensureZoneIds(); // No location, no pin.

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
    location.point = _riyadh;
    remote.zonesHere = <int>[8];
    final List<ActiveDeliveryLocation> changes = <ActiveDeliveryLocation>[];
    repository.activeLocationChanges.listen(changes.add);

    await repository.ensureZoneIds();
    await repository.usePin(_riyadh, label: 'Riyadh center');
    await pumpEventQueue();

    expect(changes, const <ActiveDeliveryLocation>[
      LiveDeliveryLocation(),
      PinnedDeliveryLocation(_riyadh, label: 'Riyadh center'),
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
