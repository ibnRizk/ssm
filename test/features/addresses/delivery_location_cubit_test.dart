import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/delivery_location.dart';
import 'package:ssm/features/addresses/domain/entities/address.dart';
import 'package:ssm/features/addresses/domain/repos/address_repository.dart';
import 'package:ssm/features/addresses/presentation/cubit/delivery_location_cubit.dart';
import 'package:ssm/features/addresses/presentation/cubit/delivery_location_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_delivery_location_repository.dart';
import '../../helpers/fake_session_repository.dart';

const Address _home = Address(
  id: 9,
  type: AddressType.home,
  contactPersonName: 'Sara',
  contactPersonNumber: '+966512345678',
  address: 'Olaya St 12',
);

class _FakeAddressRepository implements AddressRepository {
  Either<Failure, List<Address>> answer = const Right<Failure, List<Address>>(
    <Address>[_home],
  );
  int calls = 0;

  @override
  Future<Either<Failure, List<Address>>> getAddresses() async {
    calls++;
    return answer;
  }

  @override
  Future<Either<Failure, Unit>> addAddress(NewAddress address) =>
      throw UnimplementedError();

  @override
  Future<Either<Failure, Unit>> deleteAddress(int id) =>
      throw UnimplementedError();
}

void main() {
  late FakeDeliveryLocationRepository location;
  late _FakeAddressRepository addresses;
  late FakeSessionRepository session;
  late DateTime now;
  late DeliveryLocationCubit cubit;

  setUp(() {
    location = FakeDeliveryLocationRepository()
      ..activeLocation = const LiveDeliveryLocation();
    addresses = _FakeAddressRepository();
    session = FakeSessionRepository(signedIn: true);
    now = DateTime(2026, 11, 26, 12);
    cubit = DeliveryLocationCubit(
      repository: location,
      addressRepository: addresses,
      sessionRepository: session,
      now: () => now,
    );
  });

  tearDown(() => cubit.close());

  test('starts from the location already resolved', () {
    expect(cubit.state.active, const LiveDeliveryLocation());
  });

  test('picking an address switches to it', () async {
    location.answer = const Right<Failure, ActiveDeliveryLocation>(
      ChosenAddressLocation(9),
    );

    await cubit.useAddress(9);

    expect(location.switches, <int?>[9]);
    expect(cubit.state.active, const ChosenAddressLocation(9));
    expect(cubit.state.switching, isFalse);
  });

  test('a failed switch keeps the location and reports why', () async {
    location.answer = const Left<Failure, ActiveDeliveryLocation>(
      ZoneUnavailableFailure(),
    );

    await cubit.useCurrentLocation();

    expect(
      cubit.state,
      const DeliveryLocationState(
        active: LiveDeliveryLocation(),
        failure: ZoneUnavailableFailure(),
      ),
    );
  });

  test('a guest has no saved addresses — and no request', () async {
    session.signedIn = false;

    await cubit.loadAddresses();

    expect(addresses.calls, 0);
    expect(cubit.state.addresses, isEmpty);
  });

  test('a fallback address announced elsewhere gets its label', () async {
    location.announce(
      const FallbackAddressLocation(9, LocationFailureReason.unavailable),
    );
    await pumpEventQueue();

    expect(cubit.state.activeAddress, _home);
  });

  group('appResumed', () {
    test('re-reads the live location', () async {
      await cubit.appResumed();

      expect(location.refreshCalls, 1);
    });

    test('at most once per interval', () async {
      await cubit.appResumed();
      now = now.add(const Duration(seconds: 30));
      await cubit.appResumed();
      now = now.add(DeliveryLocationCubit.resumeRefreshInterval);
      await cubit.appResumed();

      expect(location.refreshCalls, 2);
    });

    test('retries when nothing resolved yet', () async {
      location.activeLocation = null;
      final DeliveryLocationCubit unresolved = DeliveryLocationCubit(
        repository: location,
        addressRepository: addresses,
        sessionRepository: session,
        now: () => now,
      );
      addTearDown(unresolved.close);

      await unresolved.appResumed();

      expect(location.refreshCalls, 1);
    });

    test('leaves a chosen address alone', () async {
      location.announce(const ChosenAddressLocation(9));
      await pumpEventQueue();

      await cubit.appResumed();

      expect(location.refreshCalls, 0);
    });

    test('never re-asks a customer who denied location', () async {
      location.announce(
        const FallbackAddressLocation(
          9,
          LocationFailureReason.permissionDenied,
        ),
      );
      await pumpEventQueue();

      await cubit.appResumed();

      expect(location.refreshCalls, 0);
    });

    test('after being sent to the settings, re-reads at once — even within '
        'the interval', () async {
      await cubit.appResumed(); // Starts the interval.
      location.turnOnAnswer = null; // No in-app prompt (iOS).
      await cubit.turnOnLocation();

      await cubit.appResumed();
      await cubit.appResumed();

      expect(location.refreshCalls, 2);
    });
  });

  group('turnOnLocation', () {
    test('turned on in-app, browses the live location', () async {
      location.announce(
        const FallbackAddressLocation(9, LocationFailureReason.serviceDisabled),
      );
      await pumpEventQueue();
      location.turnOnAnswer = const Right<Failure, ActiveDeliveryLocation>(
        LiveDeliveryLocation(),
      );

      await cubit.turnOnLocation();

      expect(cubit.state.active, const LiveDeliveryLocation());
      expect(cubit.state.switching, isFalse);
    });

    test('declined in-app, keeps the saved address', () async {
      const ActiveDeliveryLocation fallback = FallbackAddressLocation(
        9,
        LocationFailureReason.serviceDisabled,
      );
      location
        ..announce(fallback)
        ..turnOnAnswer = const Right<Failure, ActiveDeliveryLocation>(fallback);
      await pumpEventQueue();

      await cubit.turnOnLocation();

      expect(cubit.state.active, fallback);
      expect(cubit.state.failure, isNull);
    });
  });
}
