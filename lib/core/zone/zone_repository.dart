import 'package:dartz/dartz.dart';

import '../error/failures.dart';

/// The backend module every catalog, cart and order call is scoped to (sent
/// as the `moduleId` header). The customer app has a single module.
const int defaultModuleId = 1;

/// Owns the customer's current delivery zone — the `zoneId` header that
/// catalog, cart and order calls need. Lives in `core` because every
/// shopping feature depends on it. Which location the zone comes from is
/// chosen through `DeliveryLocationRepository`.
abstract class ZoneRepository {
  /// The zone to scope requests to. The first call of each launch resolves
  /// it again, so a zone the customer has since moved out of can't stick:
  /// the address the customer picked, else the zone at the device's live
  /// location, else (location unavailable) the most recent saved address's.
  /// A [LocationFailure] when there's no location and no saved address, a
  /// [ZoneUnavailableFailure] when the location is outside every zone.
  /// Offline, a saved zone is kept.
  Future<Either<Failure, List<int>>> ensureZoneIds();

  /// The zone requests are sent with right now; empty until one is resolved.
  List<int> get currentZoneIds;

  /// Emits the new zone whenever it replaces a different one — or follows a
  /// failed resolution, which a screen may be showing — so screens can
  /// reload.
  Stream<List<int>> get zoneChanges;
}
