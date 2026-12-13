import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/push/notification_target.dart';
import '../../../../core/realtime/realtime_event.dart';
import '../../../../core/realtime/realtime_repository.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/order_list_entry.dart';
import '../../domain/repos/orders_repository.dart';
import 'orders_state.dart';

/// Tab-scoped (provided at the orders route). Pages through the current
/// and the past activity — store orders, pharmacy requests and parcels —
/// each list on its own: a refresh or a page of one never waits on, or
/// overwrites, the other.
class OrdersCubit extends Cubit<OrdersState> {
  final OrdersRepository repository;

  /// With [realtime], both lists reload when the server reports a change
  /// to anything they show — an order's status or driver, a parcel's
  /// status, or a pharmacy notification — so a finished item moves to the
  /// past list on its own.
  OrdersCubit({required this.repository, RealtimeRepository? realtime})
    : super(const OrdersState()) {
    _realtimeSub = realtime?.events.where(_reloads).listen((_) => load());
  }

  StreamSubscription<RealtimeEvent>? _realtimeSub;

  static bool _reloads(RealtimeEvent event) => switch (event) {
    OrderStatusChanged() ||
    DriverAssigned() ||
    ParcelStatusChanged() ||
    WarehouseParcelStatusChanged() ||
    RealtimeReconnected() => true,
    NotificationCreated(:final String? type) => switch (type?.toLowerCase()) {
      final String t =>
        t.startsWith('ssm.pharmacy.') || t.startsWith(storeRequestTypePrefix),
      null => false,
    },
    _ => false,
  };

  @override
  Future<void> close() async {
    await _realtimeSub?.cancel();
    return super.close();
  }

  /// Per list, bumped by every first-page load. An answer for an older
  /// generation — a page of the list as it was before a refresh — is
  /// dropped instead of appending stale orders to the refreshed list.
  final Map<OrdersSection, int> _generation = <OrdersSection, int>{
    for (final OrdersSection section in OrdersSection.values) section: 0,
  };

  /// Lists whose newest first-page load is still running. A page requested
  /// meanwhile would share its generation and append to the list being
  /// replaced, so [loadMoreOf] waits for it.
  final Set<OrdersSection> _firstPageInFlight = <OrdersSection>{};

  /// (Re)loads the first page of both lists. A refresh keeps each list on
  /// screen while it runs, and through a failure.
  Future<void> load() => Future.wait<void>(<Future<void>>[
    for (final OrdersSection section in OrdersSection.values)
      _loadFirstPage(section),
  ]);

  /// The "Current | Past" switch.
  void selectSection(OrdersSection section) {
    if (section != state.section) emit(state.withSection(section));
  }

  /// The type chips — local, over what's loaded.
  void selectType(ActivityTypeFilter type) {
    if (type != state.type) emit(state.withType(type));
  }

  /// The end of the shown list was reached: pages that list. Not under the
  /// parcels chip — parcels only come on the first page.
  Future<void> loadMore() async {
    if (!state.type.pagesFurther) return;
    await loadMoreOf(state.section);
  }

  /// Fetches [section]'s next page, if any. Ignored while one — or a
  /// first-page load of that list — is in flight.
  Future<void> loadMoreOf(OrdersSection section) async {
    final OrderListState current = state.of(section);
    if (_firstPageInFlight.contains(section) ||
        current is! OrderListLoaded ||
        !current.hasMore ||
        current.loadMore is LoadMoreInProgress) {
      return;
    }
    final int generation = _generation[section]!;
    emit(
      state.withList(
        section,
        current.copyWith(loadMore: const LoadMoreInProgress()),
      ),
    );

    final int page = current.page + 1;
    final Either<Failure, OrdersPage> result = await _fetch(section, page);
    if (isClosed || generation != _generation[section]) return;

    result.fold(
      (Failure failure) => emit(
        state.withList(
          section,
          current.copyWith(loadMore: LoadMoreFailed(failure)),
        ),
      ),
      (OrdersPage next) {
        final List<OrderListEntry> orders = <OrderListEntry>[
          ...current.orders,
          ...next.orders,
        ];
        emit(
          state.withList(
            section,
            OrderListLoaded(
              orders: orders,
              items: _merge(current.items, next.feed),
              totalSize: next.totalSize,
              page: page,
              hasMore: next.hasMoreAfter(orders.length),
            ),
          ),
        );
      },
    );
  }

  /// [incoming] after [existing], without a record already shown — a page
  /// may repeat an item that moved between pages since the last fetch.
  static List<ActivityItem> _merge(
    List<ActivityItem> existing,
    List<ActivityItem> incoming,
  ) {
    final Set<(ActivityKind, int)> seen = <(ActivityKind, int)>{
      for (final ActivityItem item in existing) ?item.identity,
    };
    return <ActivityItem>[
      ...existing,
      for (final ActivityItem item in incoming)
        if (item.identity == null || seen.add(item.identity!)) item,
    ];
  }

  Future<void> _loadFirstPage(OrdersSection section) async {
    final int generation = _generation[section] = _generation[section]! + 1;
    _firstPageInFlight.add(section);
    final bool keepVisible = state.of(section) is OrderListLoaded;
    if (!keepVisible) emit(state.withList(section, const OrderListLoading()));

    final Either<Failure, OrdersPage> result;
    try {
      result = await _fetch(section, 1);
    } finally {
      // An older load finishing mustn't unblock paging for the newest one.
      // In `finally`, so an unexpected throw can't block paging for good.
      if (generation == _generation[section]) {
        _firstPageInFlight.remove(section);
      }
    }
    if (isClosed || generation != _generation[section]) return;

    result.fold(
      (Failure failure) {
        final OrderListState current = state.of(section);
        if (!keepVisible) {
          emit(state.withList(section, OrderListError(failure)));
        } else if (current is OrderListLoaded &&
            current.loadMore is LoadMoreInProgress) {
          // This load superseded that page request, whose answer is dropped.
          emit(
            state.withList(
              section,
              current.copyWith(loadMore: const LoadMoreIdle()),
            ),
          );
        }
      },
      (OrdersPage page) => emit(
        state.withList(
          section,
          OrderListLoaded(
            orders: page.orders,
            items: _merge(const <ActivityItem>[], page.feed),
            totalSize: page.totalSize,
            page: 1,
            hasMore: page.hasMoreAfter(page.orders.length),
          ),
        ),
      ),
    );
  }

  Future<Either<Failure, OrdersPage>> _fetch(
    OrdersSection section,
    int page,
  ) => switch (section) {
    OrdersSection.running => repository.getRunningOrders(page: page),
    OrdersSection.past => repository.getPastOrders(page: page),
  };
}
