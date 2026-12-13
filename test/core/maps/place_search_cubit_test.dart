import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/location/geo_point.dart';
import 'package:ssm/core/maps/map_place.dart';
import 'package:ssm/core/maps/place_search_cubit.dart';
import 'package:ssm/core/maps/place_search_state.dart';

import '../../helpers/fake_maps_repository.dart';

const Duration _debounce = Duration(milliseconds: 400);
const GeoPoint _pin = GeoPoint(latitude: 21.2146, longitude: 41.633);
const GeoPoint _mall = GeoPoint(latitude: 21.22, longitude: 41.64);
const PlaceSuggestion _mallRow = PlaceSuggestion(
  placeId: 'p1',
  title: 'Turbah Mall',
  subtitle: 'Turbah',
);

void main() {
  late FakeMapsRepository repository;
  late PlaceSearchCubit cubit;

  setUp(() {
    repository = FakeMapsRepository();
    cubit = PlaceSearchCubit(repository: repository, debounce: _debounce);
  });

  tearDown(() => cubit.close());

  group('search', () {
    test('waits for typing to pause, then searches the last text once', () {
      fakeAsync((FakeAsync async) {
        cubit.queryChanged('tu');
        async.elapse(const Duration(milliseconds: 200));
        cubit.queryChanged('tur');
        async.elapse(const Duration(milliseconds: 399));
        expect(repository.searches, isEmpty);
        expect(cubit.state.searching, isTrue);

        async.elapse(const Duration(milliseconds: 1));
        expect(repository.searches, <String>['tur']);
      });
    });

    test('shows what matched', () {
      fakeAsync((FakeAsync async) {
        cubit.queryChanged('tur');
        async.elapse(_debounce);
        repository.searchCalls.single.complete(
          const Right<Failure, List<PlaceSuggestion>>(<PlaceSuggestion>[
            _mallRow,
          ]),
        );
        async.flushMicrotasks();

        expect(
          cubit.state,
          const PlaceSearchState(suggestions: <PlaceSuggestion>[_mallRow]),
        );
      });
    });

    test('text shorter than two letters is not searched', () {
      fakeAsync((FakeAsync async) {
        cubit.queryChanged(' t ');
        async.elapse(_debounce * 2);

        expect(repository.searches, isEmpty);
        expect(cubit.state.searching, isFalse);
      });
    });

    test('a failed search is silent: no suggestions, no error', () {
      fakeAsync((FakeAsync async) {
        cubit.queryChanged('tur');
        async.elapse(_debounce);
        repository.searchCalls.single.complete(
          const Left<Failure, List<PlaceSuggestion>>(ServerFailure()),
        );
        async.flushMicrotasks();

        expect(cubit.state, const PlaceSearchState());
      });
    });

    test('an answer for older text is dropped', () {
      fakeAsync((FakeAsync async) {
        cubit.queryChanged('tur');
        async.elapse(_debounce);
        cubit.queryChanged('turbah');
        async.elapse(_debounce);

        // The newer search answers first, then the stale one.
        repository.searchCalls[1].complete(
          const Right<Failure, List<PlaceSuggestion>>(<PlaceSuggestion>[
            _mallRow,
          ]),
        );
        async.flushMicrotasks();
        repository.searchCalls[0].complete(
          const Right<Failure, List<PlaceSuggestion>>(<PlaceSuggestion>[
            PlaceSuggestion(placeId: 'old', title: 'Old'),
          ]),
        );
        async.flushMicrotasks();

        expect(cubit.state.suggestions, const <PlaceSuggestion>[_mallRow]);
      });
    });

    test('clearing drops a pending search and its suggestions', () {
      fakeAsync((FakeAsync async) {
        cubit.queryChanged('tur');
        cubit.clearSuggestions();
        async.elapse(_debounce * 2);

        expect(repository.searches, isEmpty);
        expect(cubit.state, const PlaceSearchState());
      });
    });
  });

  group('select', () {
    test('announces the picked place with its address', () async {
      unawaited(cubit.select(_mallRow));
      expect(repository.detailsRequests, <String>['p1']);

      repository.detailsCalls.single.complete(
        const Right<Failure, ResolvedPlace>(
          ResolvedPlace(point: _mall, address: 'King Abdulaziz Rd'),
        ),
      );
      await pumpEventQueue();

      expect(
        cubit.state,
        const PlaceSearchState(
          address: 'King Abdulaziz Rd',
          selection: PlaceSelection(
            ResolvedPlace(point: _mall, address: 'King Abdulaziz Rd'),
            1,
          ),
        ),
      );
    });

    test('the suggestion text stands in for a missing address', () async {
      unawaited(cubit.select(_mallRow));
      repository.detailsCalls.single.complete(
        const Right<Failure, ResolvedPlace>(ResolvedPlace(point: _mall)),
      );
      await pumpEventQueue();

      expect(cubit.state.address, 'Turbah Mall, Turbah');
      expect(cubit.state.selection?.place.address, 'Turbah Mall, Turbah');
    });

    test('picking the same place twice announces it twice', () async {
      for (int i = 0; i < 2; i++) {
        unawaited(cubit.select(_mallRow));
        repository.detailsCalls[i].complete(
          const Right<Failure, ResolvedPlace>(ResolvedPlace(point: _mall)),
        );
        await pumpEventQueue();
      }

      expect(cubit.state.selection?.sequence, 2);
    });

    test('a failed lookup is silent and moves nothing', () async {
      unawaited(cubit.select(_mallRow));
      repository.detailsCalls.single.complete(
        const Left<Failure, ResolvedPlace>(ServerFailure()),
      );
      await pumpEventQueue();

      expect(cubit.state, const PlaceSearchState());
    });

    test('a pin dragged while the lookup runs wins over it', () async {
      unawaited(cubit.select(_mallRow));
      unawaited(cubit.pinMoved(_pin));
      repository.detailsCalls.single.complete(
        const Right<Failure, ResolvedPlace>(ResolvedPlace(point: _mall)),
      );
      await pumpEventQueue();

      expect(cubit.state.selection, isNull);
    });

    test(
      'a suggestion with a point emits a selection immediately without a '
      'details lookup',
      () async {
        const PlaceSuggestion locatedRow = PlaceSuggestion(
          placeId: 'p2',
          title: 'Al Salam',
          subtitle: 'Turbah',
          point: _mall,
        );

        unawaited(cubit.select(locatedRow));
        await pumpEventQueue();

        expect(repository.detailsRequests, isEmpty,
            reason: 'placeDetails must not be called when point is known');
        expect(cubit.state.address, 'Al Salam, Turbah');
        expect(cubit.state.selection?.place.point, _mall);
        expect(cubit.state.selection?.place.address, 'Al Salam, Turbah');
      },
    );
  });

  group('pinMoved', () {
    test('names the spot under the pin', () async {
      unawaited(cubit.pinMoved(_pin));
      expect(repository.geocodes, const <GeoPoint>[_pin]);

      repository.geocodeCalls.single.complete(
        const Right<Failure, String>('Al Shifa, Turbah'),
      );
      await pumpEventQueue();

      expect(cubit.state.address, 'Al Shifa, Turbah');
    });

    test('the old address goes as soon as the pin moves', () async {
      unawaited(cubit.pinMoved(_pin));
      repository.geocodeCalls[0].complete(const Right<Failure, String>('Old'));
      await pumpEventQueue();

      unawaited(cubit.pinMoved(_mall));

      expect(cubit.state.address, isNull);
    });

    test('a failed lookup is silent — the pin still counts', () async {
      unawaited(cubit.pinMoved(_pin));
      repository.geocodeCalls.single.complete(
        const Left<Failure, String>(ServerFailure()),
      );
      await pumpEventQueue();

      expect(cubit.state, const PlaceSearchState());
    });

    test('an answer for an earlier pin is dropped', () async {
      unawaited(cubit.pinMoved(_pin));
      unawaited(cubit.pinMoved(_mall));

      repository.geocodeCalls[1].complete(const Right<Failure, String>('New'));
      await pumpEventQueue();
      repository.geocodeCalls[0].complete(const Right<Failure, String>('Old'));
      await pumpEventQueue();

      expect(cubit.state.address, 'New');
    });
  });

  test('closing cancels a pending search', () {
    fakeAsync((FakeAsync async) {
      // Its own cubit, made and closed inside the fake clock's zone.
      final PlaceSearchCubit local = PlaceSearchCubit(
        repository: repository,
        debounce: _debounce,
      );
      local.queryChanged('tur');
      local.close();
      async.elapse(_debounce * 2);

      expect(repository.searches, isEmpty);
    });
  });
}
