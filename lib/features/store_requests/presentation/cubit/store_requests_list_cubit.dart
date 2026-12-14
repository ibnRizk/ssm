import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/push/push_payload.dart';
import '../../../../core/push/push_repository.dart';
import '../../../../core/realtime/realtime_event.dart';
import '../../../../core/realtime/realtime_repository.dart';
import '../../domain/entities/store_request_details.dart';
import '../../domain/repos/store_requests_repository.dart';
import 'store_request_signal.dart';
import 'store_requests_list_state.dart';

/// "My requests" — the customer's store requests, paged 15 at a time.
/// Screen-scoped (provided at the route).
///
/// With [realtime] and [push], a store-request notification (quoted,
/// rejected, expired…) re-reads the row it names in place; one about a
/// request not on screen, or that names none, reloads the first page. A
/// socket reconnect reloads too. REST stays the source of truth.
class StoreRequestsListCubit extends Cubit<StoreRequestsListState> {
  final StoreRequestsRepository repository;
  final int pageSize;

  StoreRequestsListCubit({
    required this.repository,
    RealtimeRepository? realtime,
    PushRepository? push,
    this.pageSize = StoreRequestsRepository.pageSize,
  }) : super(const StoreRequestsListLoading()) {
    _subs = <StreamSubscription<void>>[
      ?realtime?.events.listen(_onRealtime),
      ?push?.foregroundMessages.listen(
        (PushPayload p) => _onSignal(StoreRequestSignal.ofPush(p)),
      ),
    ];
  }

  late final List<StreamSubscription<void>> _subs;

  /// Bumped by [load], so a "load more" answer for the list it replaced is
  /// dropped.
  int _generation = 0;

  void _onRealtime(RealtimeEvent event) {
    if (event is RealtimeReconnected) {
      unawaited(load());
    } else {
      _onSignal(StoreRequestSignal.ofEvent(event));
    }
  }

  void _onSignal(StoreRequestSignal? signal) {
    if (signal == null || isClosed) return;
    final StoreRequestsListState current = state;
    final int? id = signal.requestId;
    if (id != null &&
        current is StoreRequestsListLoaded &&
        current.contains(id)) {
      unawaited(refreshRequest(id));
    } else {
      unawaited(load());
    }
  }

  /// The first page. A reload keeps the list on screen until it answers;
  /// a failed reload keeps it too.
  Future<void> load() async {
    final int generation = ++_generation;
    final StoreRequestsListState before = state;
    if (before is! StoreRequestsListLoaded) {
      emit(const StoreRequestsListLoading());
    }

    final Either<Failure, StoreRequestsPage> result = await repository
        .getRequests(page: 1, limit: pageSize);
    if (isClosed || generation != _generation) return;
    result.fold(
      (Failure failure) {
        if (state is! StoreRequestsListLoaded) {
          emit(StoreRequestsListError(failure));
        }
      },
      (StoreRequestsPage page) => emit(
        StoreRequestsListLoaded(
          requests: page.requests,
          page: 1,
          hasMore: page.hasMoreAfter(page.requests.length),
        ),
      ),
    );
  }

  /// For the scroll trigger: no automatic retry after a failure — scrolling
  /// would fire one request per scroll event. The footer's button retries.
  void loadMoreOnScroll() {
    final StoreRequestsListState current = state;
    if (current is StoreRequestsListLoaded &&
        current.loadMore is LoadMoreFailed) {
      return;
    }
    unawaited(loadMore());
  }

  Future<void> loadMore() async {
    final StoreRequestsListState current = state;
    if (current is! StoreRequestsListLoaded ||
        !current.hasMore ||
        current.loadMore is LoadMoreInProgress) {
      return;
    }
    final int generation = _generation;
    emit(current.copyWith(loadMore: const LoadMoreInProgress()));

    final int nextPage = current.page + 1;
    final Either<Failure, StoreRequestsPage> result = await repository
        .getRequests(page: nextPage, limit: pageSize);
    final StoreRequestsListState latest = state;
    if (isClosed ||
        generation != _generation ||
        latest is! StoreRequestsListLoaded) {
      return;
    }
    result.fold(
      (Failure failure) =>
          emit(latest.copyWith(loadMore: LoadMoreFailed(failure))),
      (StoreRequestsPage page) {
        // A request sent meanwhile shifts the pages by one.
        final List<StoreRequestDetails> requests = <StoreRequestDetails>[
          ...latest.requests,
          for (final StoreRequestDetails r in page.requests)
            if (!latest.contains(r.id)) r,
        ];
        emit(
          latest.copyWith(
            requests: requests,
            page: nextPage,
            hasMore: page.hasMoreAfter(requests.length),
            loadMore: const LoadMoreIdle(),
          ),
        );
      },
    );
  }

  /// Re-reads one row — after its details screen closes, or a notification
  /// about it — in place, so the pages loaded and the scroll position stay.
  /// A failed read leaves the row as it was.
  Future<void> refreshRequest(int requestId) async {
    final Either<Failure, StoreRequestDetails> result = await repository
        .getRequest(requestId);
    final StoreRequestsListState current = state;
    if (isClosed || current is! StoreRequestsListLoaded) return;
    result.fold((_) {}, (StoreRequestDetails fresh) {
      emit(
        current.copyWith(
          requests: <StoreRequestDetails>[
            for (final StoreRequestDetails row in current.requests)
              row.id == requestId ? fresh : row,
          ],
        ),
      );
    });
  }

  @override
  Future<void> close() async {
    for (final StreamSubscription<void> sub in _subs) {
      await sub.cancel();
    }
    return super.close();
  }
}
