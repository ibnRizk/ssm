import 'package:dartz/dartz.dart';

import '../error/failures.dart';
import '../location/delivery_location.dart';

/// Where the customer browses from: their live location by default, or a
/// saved address they picked. Implemented by the zone repository, which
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
  /// asked to be turned on where that's possible in-app; declined — or
  /// access denied — the most recent saved address stands in. On failure
  /// the previous choice, and the zone, stay as they were.
  Future<Either<Failure, ActiveDeliveryLocation>> useCurrentLocation();

  /// The customer asked to turn location services on: in-app where the
  /// platform offers it — the result of browsing from the live location
  /// then — else the device's location settings are opened and the answer
  /// is null; [refresh] on their return picks the location up.
  Future<Either<Failure, ActiveDeliveryLocation>?> turnOnLocation();

  /// Browse from the saved address [addressId]. On failure the previous
  /// choice, and the zone, stay as they were.
  Future<Either<Failure, ActiveDeliveryLocation>> useAddress(int addressId);

  /// Re-resolves the zone with the current choice — after the saved
  /// addresses changed, or the customer may have moved or turned location
  /// on. A chosen address that no longer exists falls back to the live
  /// location. Runs in the background, so it never prompts the customer.
  Future<Either<Failure, ActiveDeliveryLocation>> refresh();
}
