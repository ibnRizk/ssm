import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/error/failures.dart';
import 'package:ssm/core/push/push_payload.dart';
import 'package:ssm/core/realtime/realtime_event.dart';
import 'package:ssm/features/store_requests/domain/entities/store_request_details.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_requests_list_cubit.dart';
import 'package:ssm/features/store_requests/presentation/cubit/store_requests_list_state.dart';

import '../../helpers/fake_push_repository.dart';
import '../../helpers/fake_realtime_repository.dart';
import '../../helpers/fake_store_requests_repository.dart';

StoreRequestDetails _request(
  int id, {
  StoreRequestStatus status = StoreRequestStatus.pending,
  double? total,
}) => StoreRequestDetails(id: id, status: status, totalAmount: total);

StoreRequestsPage _page(List<int> ids, {required int total}) =>
    StoreRequestsPage(
      requests: <StoreRequestDetails>[for (final int id in ids) _request(id)],
      totalSize: total,
    );

StoreRequestsListLoaded _loaded(StoreRequestsListCubit cubit) =>
    cubit.state as StoreRequestsListLoaded;

List<int> _ids(StoreRequestsListCubit cubit) =>
    _loaded(cubit).requests.map((StoreRequestDetails r) => r.id).toList();

void main() {
  late FakeStoreRequestsRepository repository;
  late FakeRealtimeRepository realtime;
  late FakePushRepository push;
  late StoreRequestsListCubit cubit;

  setUp(() {
    repository = FakeStoreRequestsRepository();
    realtime = FakeRealtimeRepository();
    push = FakePushRepository();
    cubit = StoreRequestsListCubit(
      repository: repository,
      realtime: realtime,
      push: push,
    );
  });

  tearDown(() => cubit.close());

  group('load', () {
    test('starts loading and shows the first page, 15 per page', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9, 7, 6], total: 3),
      );
      expect(cubit.state, const StoreRequestsListLoading());

      await cubit.load();

      expect(_ids(cubit), <int>[9, 7, 6]);
      expect(_loaded(cubit).hasMore, isFalse);
      expect(repository.pagesAsked, <int>[1]);
      expect(repository.limitsAsked, <int>[15]);
    });

    test('an empty list is loaded, not an error', () async {
      await cubit.load();

      expect(_loaded(cubit).requests, isEmpty);
    });

    test('a first-load failure is an error', () async {
      repository.pages[1] = const Left<Failure, StoreRequestsPage>(
        NetworkFailure(),
      );

      await cubit.load();

      expect(cubit.state, const StoreRequestsListError(NetworkFailure()));
    });

    test('a reload shows the updated statuses', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9], total: 1),
      );
      await cubit.load();
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        StoreRequestsPage(
          requests: <StoreRequestDetails>[
            _request(9, status: StoreRequestStatus.quoted, total: 90),
          ],
          totalSize: 1,
        ),
      );

      await cubit.load();

      expect(_loaded(cubit).requests.single.status, StoreRequestStatus.quoted);
      expect(_loaded(cubit).requests.single.totalAmount, 90);
    });

    test('a failed reload keeps the list on screen', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9], total: 1),
      );
      await cubit.load();
      repository.pages[1] = const Left<Failure, StoreRequestsPage>(
        NetworkFailure(),
      );

      await cubit.load();

      expect(_ids(cubit), <int>[9]);
    });

    test('a reload keeps the list visible while it runs', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9], total: 1),
      );
      await cubit.load();
      repository.pageGate = Completer<void>();

      final Future<void> reload = cubit.load();

      expect(cubit.state, isA<StoreRequestsListLoaded>());
      repository.pageGate!.complete();
      await reload;
    });
  });

  group('loadMore', () {
    setUp(() {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9, 8], total: 4),
      );
      repository.pages[2] = Right<Failure, StoreRequestsPage>(
        _page(<int>[7, 6], total: 4),
      );
    });

    test('appends the next page and stops at the total', () async {
      await cubit.load();
      expect(_loaded(cubit).hasMore, isTrue);

      await cubit.loadMore();

      expect(_ids(cubit), <int>[9, 8, 7, 6]);
      expect(_loaded(cubit).page, 2);
      expect(_loaded(cubit).hasMore, isFalse);
      expect(repository.pagesAsked, <int>[1, 2]);
    });

    test('drops a row already shown (pages shifted)', () async {
      repository.pages[2] = Right<Failure, StoreRequestsPage>(
        _page(<int>[8, 7], total: 4),
      );
      await cubit.load();

      await cubit.loadMore();

      expect(_ids(cubit), <int>[9, 8, 7]);
    });

    test('a failure is kept on the footer; scrolling does not retry', () async {
      repository.pages[2] = const Left<Failure, StoreRequestsPage>(
        NetworkFailure(),
      );
      await cubit.load();

      await cubit.loadMore();
      expect(_loaded(cubit).loadMore, const LoadMoreFailed(NetworkFailure()));

      cubit.loadMoreOnScroll();
      await pumpEventQueue();
      expect(repository.pagesAsked, <int>[1, 2]);
    });

    test('nothing more is fetched without more pages', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9], total: 1),
      );
      await cubit.load();

      await cubit.loadMore();

      expect(repository.pagesAsked, <int>[1]);
    });
  });

  group('refreshRequest', () {
    test('replaces only that row, in place', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9, 7], total: 2),
      );
      await cubit.load();
      repository.detailsAnswer = Right<Failure, StoreRequestDetails>(
        _request(7, status: StoreRequestStatus.quoted, total: 90),
      );

      await cubit.refreshRequest(7);

      expect(_ids(cubit), <int>[9, 7]);
      expect(_loaded(cubit).requests.last.status, StoreRequestStatus.quoted);
      expect(_loaded(cubit).requests.last.totalAmount, 90);
    });

    test('a failed read leaves the row as it was', () async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9], total: 1),
      );
      await cubit.load();
      repository.detailsAnswer = const Left<Failure, StoreRequestDetails>(
        NetworkFailure(),
      );

      await cubit.refreshRequest(9);

      expect(_loaded(cubit).requests.single, _request(9));
    });
  });

  group('notifications', () {
    setUp(() async {
      repository.pages[1] = Right<Failure, StoreRequestsPage>(
        _page(<int>[9, 7], total: 2),
      );
      await cubit.load();
      repository.pagesAsked.clear();
    });

    test(
      'ssm.store_request.quoted for a shown row re-reads that row',
      () async {
        repository.detailsAnswer = Right<Failure, StoreRequestDetails>(
          _request(7, status: StoreRequestStatus.quoted, total: 90),
        );

        realtime.emit(
          const NotificationCreated(
            type: 'ssm.store_request.quoted',
            entityType: 'store_request',
            entityId: '7',
          ),
        );
        await pumpEventQueue();

        expect(repository.detailsAsked, <int>[7]);
        expect(repository.pagesAsked, isEmpty);
        expect(_loaded(cubit).requests.last.status, StoreRequestStatus.quoted);
      },
    );

    test(
      'ssm.store_request.rejected as a data-only push re-reads the row',
      () async {
        repository.detailsAnswer = Right<Failure, StoreRequestDetails>(
          _request(9, status: StoreRequestStatus.rejected),
        );

        push.foreground.add(
          const PushPayload(
            type: 'ssm.store_request.rejected',
            entityType: 'store_request',
            entityId: '9',
          ),
        );
        await pumpEventQueue();

        expect(repository.detailsAsked, <int>[9]);
        expect(
          _loaded(cubit).requests.first.status,
          StoreRequestStatus.rejected,
        );
      },
    );

    test('a request not on screen reloads the first page', () async {
      realtime.emit(
        const NotificationCreated(
          type: 'ssm.store_request.quoted',
          entityType: 'store_request',
          entityId: '42',
        ),
      );
      await pumpEventQueue();

      expect(repository.pagesAsked, <int>[1]);
      expect(repository.detailsAsked, isEmpty);
    });

    test('one that names no request reloads the first page', () async {
      realtime.emit(
        const NotificationCreated(type: 'ssm.store_request.expired'),
      );
      await pumpEventQueue();

      expect(repository.pagesAsked, <int>[1]);
    });

    test('a socket reconnect reloads', () async {
      realtime.emit(const RealtimeReconnected());
      await pumpEventQueue();

      expect(repository.pagesAsked, <int>[1]);
    });

    test('unrelated notifications are ignored', () async {
      realtime.emit(
        const NotificationCreated(
          type: 'ssm.pharmacy.request_quoted',
          entityType: 'pharmacy_request',
          entityId: '7',
        ),
      );
      push.foreground.add(
        const PushPayload(
          type: 'ssm.order.status_changed',
          entityType: 'order',
          entityId: '7',
        ),
      );
      await pumpEventQueue();

      expect(repository.pagesAsked, isEmpty);
      expect(repository.detailsAsked, isEmpty);
    });
  });
}
