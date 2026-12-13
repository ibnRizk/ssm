import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/delivery/delivery_point.dart';
import 'package:ssm/core/delivery/delivery_point_remote_data_source.dart';
import 'package:ssm/core/delivery/delivery_point_repository_impl.dart';
import 'package:ssm/core/error/exceptions.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';

const GeoPoint _point = GeoPoint(latitude: 21.2215, longitude: 41.6279);

class _FakeRemote implements DeliveryPointRemoteDataSource {
  Object? error;
  DeliveryPoint? result;

  @override
  Future<DeliveryPoint> check({
    required int storeId,
    required GeoPoint point,
  }) async {
    if (error case final Object e) throw e;
    return result!;
  }
}

const DeliveryPoint _dp = DeliveryPoint(
  storeId: 26,
  address: 'السلام, تربة',
  location: _point,
  distanceKm: 2.986,
  deliveryCharge: 11.5,
);

void main() {
  late _FakeRemote remote;
  late DeliveryPointRepositoryImpl repository;

  setUp(() {
    remote = _FakeRemote();
    repository = DeliveryPointRepositoryImpl(remote: remote);
  });

  group('check', () {
    test('a successful response is wrapped in Right', () async {
      remote.result = _dp;

      final Either<Failure, DeliveryPoint> result = await repository.check(
        storeId: 26,
        point: _point,
      );

      expect(result, Right<Failure, DeliveryPoint>(_dp));
    });

    test(
      'ServerException with coordinates code maps to ServerFailure with that code',
      () async {
        remote.error = const ServerException(code: deliveryOutOfZoneCode);

        final Either<Failure, DeliveryPoint> result = await repository.check(
          storeId: 26,
          point: _point,
        );

        expect(
          result,
          const Left<Failure, DeliveryPoint>(
            ServerFailure(code: deliveryOutOfZoneCode),
          ),
        );
      },
    );

    test('NotFoundException maps to NotFoundFailure', () async {
      remote.error = const NotFoundException();

      final Either<Failure, DeliveryPoint> result = await repository.check(
        storeId: 26,
        point: _point,
      );

      expect(result, const Left<Failure, DeliveryPoint>(NotFoundFailure()));
    });

    test('a plain ServerException maps to ServerFailure without a code', () async {
      remote.error = const ServerException();

      final Either<Failure, DeliveryPoint> result = await repository.check(
        storeId: 26,
        point: _point,
      );

      expect(
        result,
        isA<Left<Failure, DeliveryPoint>>().having(
          (Left<Failure, DeliveryPoint> l) => l.value,
          'failure',
          isA<ServerFailure>().having(
            (ServerFailure f) => f.code,
            'code',
            isNull,
          ),
        ),
      );
    });
  });
}
