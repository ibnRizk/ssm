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

  /// Browse from the live location (falling back to the most recent saved
  /// address when the device can't tell where it is). On failure the
  /// previous choice, and the zone, stay as they were.
  Future<Either<Failure, ActiveDeliveryLocation>> useCurrentLocation();

  /// Browse from the saved address [addressId]. On failure the previous
  /// choice, and the zone, stay as they were.
  Future<Either<Failure, ActiveDeliveryLocation>> useAddress(int addressId);

  /// Re-resolves the zone with the current choice — after the saved
  /// addresses changed, or the customer may have moved or turned location
  /// on. A chosen address that no longer exists falls back to the live
  /// location.
  Future<Either<Failure, ActiveDeliveryLocation>> refresh();

  /// Opens the settings that fix [reason] (location services, or the app's
  /// location access). False when they couldn't be opened.
  Future<bool> openLocationSettings(LocationFailureReason reason);
}
