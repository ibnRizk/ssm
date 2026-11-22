import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/route_leg.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_parcel_status.dart';
import 'package:ssm/features/c2c_parcels/domain/entities/c2c_route_leg.dart';

const GeoPoint _pickup = GeoPoint(latitude: 21.2146, longitude: 41.633);
const GeoPoint _dropoff = GeoPoint(latitude: 21.22, longitude: 41.64);
const GeoPoint _driver = GeoPoint(latitude: 21.21, longitude: 41.62);

void main() {
  RouteLeg? leg(
    C2cParcelStatus status, {
    GeoPoint? pickup = _pickup,
    GeoPoint? dropoff = _dropoff,
    GeoPoint? driver = _driver,
  }) => c2cRouteLeg(
    status: status,
    pickup: pickup,
    dropoff: dropoff,
    driver: driver,
  );

  test('driver accepted: from the driver to the pickup', () {
    expect(
      leg(C2cParcelStatus.driverAccepted),
      const RouteLeg(stage: 'to_pickup', origin: _driver, destination: _pickup),
    );
  });

  test('driver accepted without a pickup point (recipient): no leg', () {
    expect(leg(C2cParcelStatus.driverAccepted, pickup: null), isNull);
  });

  test('on the way: pickup to drop-off — fixed ends, one route', () {
    for (final C2cParcelStatus status in <C2cParcelStatus>[
      C2cParcelStatus.driverAtPickup,
      C2cParcelStatus.pickedUp,
      C2cParcelStatus.outForDelivery,
      C2cParcelStatus.failedDelivery,
    ]) {
      expect(
        leg(status),
        const RouteLeg(
          stage: 'delivery',
          origin: _pickup,
          destination: _dropoff,
        ),
        reason: '$status',
      );
    }
  });

  test('before a driver: the same delivery route, as a preview', () {
    expect(leg(C2cParcelStatus.dispatching, driver: null)?.origin, _pickup);
    expect(
      leg(C2cParcelStatus.dispatching, driver: null)?.id,
      leg(C2cParcelStatus.outForDelivery)?.id,
    );
  });

  test('recipient on the way: from the driver, who has no pickup point', () {
    expect(
      leg(C2cParcelStatus.outForDelivery, pickup: null),
      const RouteLeg(stage: 'delivery', origin: _driver, destination: _dropoff),
    );
  });

  test('returning: drop-off back to the pickup', () {
    expect(
      leg(C2cParcelStatus.returningToSender),
      const RouteLeg(stage: 'return', origin: _dropoff, destination: _pickup),
    );
  });

  test('final parcels have no leg', () {
    for (final C2cParcelStatus status in <C2cParcelStatus>[
      C2cParcelStatus.delivered,
      C2cParcelStatus.returnedToSender,
      C2cParcelStatus.cancelled,
    ]) {
      expect(leg(status), isNull, reason: '$status');
    }
  });

  test('no drop-off point: no delivery leg', () {
    expect(leg(C2cParcelStatus.pickedUp, dropoff: null), isNull);
  });
}
