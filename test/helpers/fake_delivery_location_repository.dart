import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/delivery_location.dart';
import 'package:ssm/core/zone/delivery_location_repository.dart';

/// Records every switch and refresh; [answer] is what each one returns.
class FakeDeliveryLocationRepository implements DeliveryLocationRepository {
  final StreamController<ActiveDeliveryLocation> _changes =
      StreamController<ActiveDeliveryLocation>.broadcast(sync: true);

  @override
  ActiveDeliveryLocation? activeLocation;

  Either<Failure, ActiveDeliveryLocation> answer =
      const Right<Failure, ActiveDeliveryLocation>(LiveDeliveryLocation());

  /// `null` for "use current location", else the address id.
  final List<int?> switches = <int?>[];
  int refreshCalls = 0;

  /// What [turnOnLocation] answers; null means "sent to the settings".
  Either<Failure, ActiveDeliveryLocation>? turnOnAnswer;
  int turnOnCalls = 0;

  /// Announces [active], as a resolution elsewhere in the app would.
  void announce(ActiveDeliveryLocation active) {
    activeLocation = active;
    _changes.add(active);
  }

  @override
  Stream<ActiveDeliveryLocation> get activeLocationChanges => _changes.stream;

  @override
  Future<Either<Failure, ActiveDeliveryLocation>> useCurrentLocation() async {
    switches.add(null);
    return answer;
  }

  @override
  Future<Either<Failure, ActiveDeliveryLocation>> useAddress(
    int addressId,
  ) async {
    switches.add(addressId);
    return answer;
  }

  @override
  Future<Either<Failure, ActiveDeliveryLocation>> refresh() async {
    refreshCalls++;
    return answer;
  }

  @override
  Future<Either<Failure, ActiveDeliveryLocation>?> turnOnLocation() async {
    turnOnCalls++;
    return turnOnAnswer;
  }
}
