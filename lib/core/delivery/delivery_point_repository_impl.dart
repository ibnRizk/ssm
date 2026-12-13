import 'package:dartz/dartz.dart';

import '../api/safe_api_call.dart';
import '../error/failures.dart';
import '../location/geo_point.dart';
import 'delivery_point.dart';
import 'delivery_point_remote_data_source.dart';
import 'delivery_point_repository.dart';

class DeliveryPointRepositoryImpl implements DeliveryPointRepository {
  final DeliveryPointRemoteDataSource remote;

  const DeliveryPointRepositoryImpl({required this.remote});

  @override
  Future<Either<Failure, DeliveryPoint>> check({
    required int storeId,
    required GeoPoint point,
  }) => safeApiCall(() => remote.check(storeId: storeId, point: point));
}
