import 'package:dartz/dartz.dart';

import '../error/failures.dart';
import '../location/geo_point.dart';
import 'delivery_point.dart';

/// Turns a GPS fix or map pin into a [DeliveryPoint] for one store — shared
/// by checkout and the pharmacy request, which both deliver to a one-time
/// pin.
abstract class DeliveryPointRepository {
  /// A pin outside the store's zone is a [ServerFailure] with
  /// [deliveryOutOfZoneCode]; an unknown store a [NotFoundFailure].
  Future<Either<Failure, DeliveryPoint>> check({
    required int storeId,
    required GeoPoint point,
  });
}
