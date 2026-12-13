import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/delivery_location.dart';
import 'package:ssm/core/location/delivery_location_cubit.dart';
import 'package:ssm/core/location/delivery_location_state.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/location/widgets/delivery_location_selector.dart';

import '../../helpers/fake_delivery_location_repository.dart';

const GeoPoint _riyadh = GeoPoint(latitude: 24.7136, longitude: 46.6753);

void main() {
  late FakeDeliveryLocationRepository repository;
  late DeliveryLocationCubit sut;

  setUp(() {
    repository = FakeDeliveryLocationRepository();
    sut = DeliveryLocationCubit(repository: repository);
  });

  tearDown(() => sut.close());

  test('starts with the repository active location', () {
    repository = FakeDeliveryLocationRepository()
      ..activeLocation = const LiveDeliveryLocation();
    sut = DeliveryLocationCubit(repository: repository);

    expect(sut.state.active, const LiveDeliveryLocation());
  });

  test('starts with null active when repository has no location yet', () {
    expect(sut.state.active, isNull);
  });

  test('follows activeLocationChanges from the repository', () async {
    final Future<void> expectation = expectLater(
      sut.stream,
      emitsInOrder(<DeliveryLocationState>[
        const DeliveryLocationState(active: LiveDeliveryLocation()),
        const DeliveryLocationState(active: PinnedDeliveryLocation(_riyadh)),
      ]),
    );

    repository.announce(const LiveDeliveryLocation());
    repository.announce(const PinnedDeliveryLocation(_riyadh));
    await expectation;
  });

  group('usePin', () {
    test('success emits switching=true then active=PinnedDeliveryLocation',
        () async {
      repository.answer = const Right<Failure, ActiveDeliveryLocation>(
        PinnedDeliveryLocation(_riyadh, label: 'Riyadh center'),
      );
      final Future<void> expectation = expectLater(
        sut.stream,
        emitsInOrder(<DeliveryLocationState>[
          const DeliveryLocationState(switching: true),
          const DeliveryLocationState(
            active: PinnedDeliveryLocation(_riyadh, label: 'Riyadh center'),
          ),
        ]),
      );

      await sut.usePin(_riyadh, label: 'Riyadh center');
      await expectation;
    });

    test('records the pin point in the repository switches list', () async {
      await sut.usePin(_riyadh, label: 'Home');

      expect(repository.switches, <GeoPoint?>[_riyadh]);
    });

    test('failure emits switching=true then the failure, previous active stays',
        () async {
      repository
        ..activeLocation = const LiveDeliveryLocation()
        ..answer = const Left<Failure, ActiveDeliveryLocation>(
          ZoneUnavailableFailure(),
        );
      await sut.close();
      sut = DeliveryLocationCubit(repository: repository);

      final Future<void> expectation = expectLater(
        sut.stream,
        emitsInOrder(<DeliveryLocationState>[
          const DeliveryLocationState(
            active: LiveDeliveryLocation(),
            switching: true,
          ),
          const DeliveryLocationState(
            active: LiveDeliveryLocation(),
            failure: ZoneUnavailableFailure(),
          ),
        ]),
      );

      await sut.usePin(_riyadh);
      await expectation;
    });

    test('a second usePin while one is in flight is ignored', () async {
      // Start the first call — it emits switching=true synchronously before
      // the first await, so the second call finds switching=true and exits.
      final Future<void> first = sut.usePin(_riyadh);
      await sut.usePin(_riyadh); // blocked by switching guard
      await first;

      expect(repository.switches, hasLength(1));
    });
  });

  group('useCurrentLocation', () {
    test('success emits switching=true then active=LiveDeliveryLocation',
        () async {
      repository.answer = const Right<Failure, ActiveDeliveryLocation>(
        LiveDeliveryLocation(),
      );
      final Future<void> expectation = expectLater(
        sut.stream,
        emitsInOrder(<DeliveryLocationState>[
          const DeliveryLocationState(switching: true),
          const DeliveryLocationState(active: LiveDeliveryLocation()),
        ]),
      );

      await sut.useCurrentLocation();
      await expectation;
      expect(repository.switches, <GeoPoint?>[null]);
    });

    test('failure emits switching=true then the failure', () async {
      repository.answer = const Left<Failure, ActiveDeliveryLocation>(
        LocationFailure(reason: LocationFailureReason.serviceDisabled),
      );
      final Future<void> expectation = expectLater(
        sut.stream,
        emitsInOrder(<DeliveryLocationState>[
          const DeliveryLocationState(switching: true),
          const DeliveryLocationState(
            failure: LocationFailure(
              reason: LocationFailureReason.serviceDisabled,
            ),
          ),
        ]),
      );

      await sut.useCurrentLocation();
      await expectation;
    });
  });

  group('turnOnLocation', () {
    test('when repository enables in-app, delegates result to state', () async {
      repository.turnOnAnswer = const Right<Failure, ActiveDeliveryLocation>(
        LiveDeliveryLocation(),
      );
      final Future<void> expectation = expectLater(
        sut.stream,
        emitsInOrder(<DeliveryLocationState>[
          const DeliveryLocationState(switching: true),
          const DeliveryLocationState(active: LiveDeliveryLocation()),
        ]),
      );

      await sut.turnOnLocation();
      await expectation;
      expect(repository.turnOnCalls, 1);
    });

    test('when repository opens settings (returns null), '
        'emits switching=false and awaits appResumed', () async {
      repository.turnOnAnswer = null;
      final Future<void> expectation = expectLater(
        sut.stream,
        emitsInOrder(<DeliveryLocationState>[
          const DeliveryLocationState(switching: true),
          const DeliveryLocationState(switching: false),
        ]),
      );

      await sut.turnOnLocation();
      await expectation;
    });

    test('a second tap while one is in flight is ignored', () async {
      repository.turnOnAnswer = null;

      final Future<void> first = sut.turnOnLocation();
      await sut.turnOnLocation(); // blocked by switching guard
      await first;

      expect(repository.turnOnCalls, 1);
    });
  });

  group('appResumed', () {
    late DateTime currentTime;

    setUp(() {
      currentTime = DateTime(2024, 1, 1, 12, 0, 0);
      repository = FakeDeliveryLocationRepository()
        ..activeLocation = const LiveDeliveryLocation();
      sut = DeliveryLocationCubit(
        repository: repository,
        now: () => currentTime,
      );
    });

    test('refreshes the live location on the first resume', () async {
      await sut.appResumed();

      expect(repository.refreshCalls, 1);
    });

    test('does not refresh again within the throttle window', () async {
      await sut.appResumed(); // first; records _lastResumeRefresh

      currentTime = currentTime.add(const Duration(minutes: 1));
      await sut.appResumed(); // within the 2-minute window

      expect(repository.refreshCalls, 1);
    });

    test('refreshes again once the throttle window expires', () async {
      await sut.appResumed();

      currentTime =
          currentTime.add(DeliveryLocationCubit.resumeRefreshInterval);
      await sut.appResumed();

      expect(repository.refreshCalls, 2);
    });

    test('skips refresh for a pinned location', () async {
      repository.activeLocation = const PinnedDeliveryLocation(_riyadh);
      await sut.close();
      sut = DeliveryLocationCubit(
        repository: repository,
        now: () => currentTime,
      );

      await sut.appResumed();

      expect(repository.refreshCalls, 0);
    });

    test('refreshes after turnOnLocation sent the customer to settings, '
        'even within the throttle window', () async {
      repository.turnOnAnswer = null;
      await sut.turnOnLocation(); // sets awaitingSettings = true

      currentTime = currentTime.add(const Duration(seconds: 5));
      await sut.appResumed();

      expect(repository.refreshCalls, 1);
    });

    test('a pinned location is refreshed when awaiting settings', () async {
      repository
        ..activeLocation = const PinnedDeliveryLocation(_riyadh)
        ..turnOnAnswer = null;
      await sut.close();
      sut = DeliveryLocationCubit(
        repository: repository,
        now: () => currentTime,
      );
      await sut.turnOnLocation(); // sets awaitingSettings = true

      await sut.appResumed();

      // fromSettings=true overrides the followsLocation guard.
      expect(repository.refreshCalls, 1);
    });

    test('clears awaitingSettings after the first resume following settings',
        () async {
      repository.turnOnAnswer = null;
      await sut.turnOnLocation();

      await sut.appResumed(); // first: fromSettings=true, refreshes
      await sut.appResumed(); // second: awaitingSettings now false, within window

      expect(repository.refreshCalls, 1);
    });
  });

  // locationFixFor tests for cases that return null only (no Strings lookup
  // triggered, so no GetIt/AppLocalizations setup needed). The non-null
  // branches require widget-test infrastructure with GetIt configured.
  group('locationFixFor — null-mapping cases', () {
    test('NetworkFailure has no fix — plain retry', () {
      expect(locationFixFor(const NetworkFailure()), isNull);
    });

    test('ServerFailure has no fix — plain retry', () {
      expect(locationFixFor(const ServerFailure()), isNull);
    });

    test('CacheFailure has no fix — plain retry', () {
      expect(locationFixFor(const CacheFailure()), isNull);
    });

    test('UnauthorizedFailure has no fix — plain retry', () {
      expect(locationFixFor(const UnauthorizedFailure()), isNull);
    });
  });
}
