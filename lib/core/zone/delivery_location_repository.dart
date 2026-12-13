import 'package:dartz/dartz.dart';

import '../error/failures.dart';
import '../location/delivery_location.dart';
import '../location/geo_point.dart';

/// Where the customer browses from: their live location by default, or a
/// spot they picked on the map. Implemented by the zone repository, which
/// turns the choice into the `zoneId` header — see `ZoneRepository`.
///
/// Every switch re-resolves the zone straight away; screens showing the old
/// zone's catalog reload through `ZoneRepository.zoneChanges`.
abstract class DeliveryLocationRepository {
  /// What the catalog is scoped to; null until the zone is first resolved.
  ActiveDeliveryLocation? get activeLocation;

  /// Emits whenever [activeLocation] changes — even within the same zone,
  /// so the location selector can follow.
  Stream<ActiveDeliveryLocation> get activeLocationChanges;

  /// Browse from the live location. Location services that are off are
  /// asked to be turned on where that's possible in-app. On failure the
  /// previous choice, and the zone, stay as they were.
  Future<Either<Failure, ActiveDeliveryLocation>> useCurrentLocation();

  /// The customer asked to turn location services on: in-app where the
  /// platform offers it — the result of browsing from the live location
  /// then — else the device's location settings are opened and the answer
  /// is null; [refresh] on their return picks the location up.
  Future<Either<Failure, ActiveDeliveryLocation>?> turnOnLocation();

  /// Browse from [point], picked on the map — needs no GPS, so it works
  /// with location off or denied, and for guests. Outside every zone is a
  /// [ZoneUnavailableFailure]; on failure the previous choice stays.
  Future<Either<Failure, ActiveDeliveryLocation>> usePin(
    GeoPoint point, {
    String? label,
  });

  /// Re-resolves the zone with the current choice — the customer may have
  /// moved or turned location on. Runs in the background, so it never
  /// prompts the customer.
  Future<Either<Failure, ActiveDeliveryLocation>> refresh();
}
