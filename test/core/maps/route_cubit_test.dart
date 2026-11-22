import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/route_cubit.dart';
import 'package:ssm/core/maps/route_leg.dart';

import '../../helpers/fake_maps_repository.dart';

const GeoPoint _store = GeoPoint(latitude: 21.2146, longitude: 41.633);
const GeoPoint _home = GeoPoint(latitude: 21.22, longitude: 41.64);
const GeoPoint _courier = GeoPoint(latitude: 21.21, longitude: 41.62);
const GeoPoint _courierLater = GeoPoint(latitude: 21.211, longitude: 41.621);
const List<GeoPoint> _path = <GeoPoint>[_courier, _store];

void main() {
  late FakeMapsRepository repository;
  late RouteCubit cubit;

  setUp(() {
    repository = FakeMapsRepository();
    cubit = RouteCubit(repository: repository);
  });

  tearDown(() => cubit.close());

  RouteLeg toStore(GeoPoint? courier) =>
      RouteLeg(stage: 'to_store', origin: courier, destination: _store);

  Future<void> answer(int call, Either<Failure, List<GeoPoint>> result) async {
    repository.routeCalls[call].complete(result);
    await pumpEventQueue();
  }

  test('fetches a new leg\'s route and shows it', () async {
    unawaited(cubit.follow(toStore(_courier)));
    expect(cubit.state.status, RouteStatus.loading);
    expect(repository.routes, <(GeoPoint, GeoPoint)>[(_courier, _store)]);

    await answer(0, const Right<Failure, List<GeoPoint>>(_path));

    expect(
      cubit.state,
      RouteState(
        status: RouteStatus.ready,
        legId: toStore(_courier).id,
        path: _path,
      ),
    );
  });

  test('a moving courier on the same leg never re-fetches', () async {
    unawaited(cubit.follow(toStore(_courier)));
    await answer(0, const Right<Failure, List<GeoPoint>>(_path));

    for (int i = 0; i < 5; i++) {
      await cubit.follow(toStore(_courierLater));
    }

    expect(repository.routes, hasLength(1));
    expect(cubit.state.path, _path);
  });

  test('a leg whose start is unknown waits, then fetches once it is', () async {
    await cubit.follow(toStore(null));
    expect(repository.routes, isEmpty);
    expect(cubit.state, const RouteState());

    unawaited(cubit.follow(toStore(_courier)));
    expect(repository.routes, hasLength(1));
  });

  test(
    'a failed route shows markers only and is not retried for the leg',
    () async {
      unawaited(cubit.follow(toStore(_courier)));
      await answer(0, const Left<Failure, List<GeoPoint>>(ServerFailure()));

      expect(cubit.state.status, RouteStatus.unavailable);
      expect(cubit.state.path, isEmpty);

      await cubit.follow(toStore(_courierLater));
      expect(repository.routes, hasLength(1));
    },
  );

  test('the next leg replaces the route', () async {
    unawaited(cubit.follow(toStore(_courier)));
    await answer(0, const Right<Failure, List<GeoPoint>>(_path));

    const RouteLeg delivery = RouteLeg(
      stage: 'delivery',
      origin: _store,
      destination: _home,
    );
    unawaited(cubit.follow(delivery));
    // The old leg's line is gone while the new one loads.
    expect(cubit.state.path, isEmpty);
    await answer(
      1,
      const Right<Failure, List<GeoPoint>>(<GeoPoint>[_store, _home]),
    );

    expect(cubit.state.legId, delivery.id);
    expect(cubit.state.path, const <GeoPoint>[_store, _home]);
  });

  test('an answer for a leg already left behind is dropped', () async {
    unawaited(cubit.follow(toStore(_courier)));
    const RouteLeg delivery = RouteLeg(
      stage: 'delivery',
      origin: _store,
      destination: _home,
    );
    unawaited(cubit.follow(delivery));

    await answer(0, const Right<Failure, List<GeoPoint>>(_path));

    expect(cubit.state.legId, delivery.id);
    expect(cubit.state.status, RouteStatus.loading);
  });

  test('no leg (delivery over) clears the route', () async {
    unawaited(cubit.follow(toStore(_courier)));
    await answer(0, const Right<Failure, List<GeoPoint>>(_path));

    await cubit.follow(null);

    expect(cubit.state, const RouteState());
  });

  test('a moved destination is a new leg', () {
    expect(
      toStore(_courier).id,
      isNot(
        const RouteLeg(
          stage: 'to_store',
          origin: _courier,
          destination: _home,
        ).id,
      ),
    );
    expect(toStore(_courier).id, toStore(_courierLater).id);
  });
}
