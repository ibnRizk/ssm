import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/pagination/load_more_status.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/order_list_entry.dart';

export '../../../../core/pagination/load_more_status.dart';

/// The two lists the tab pages through independently — also the tab's
/// "Current | Past" switch.
enum OrdersSection { running, past }

/// The type chips: everything, store orders, pharmacy requests, parcels.
/// Filters locally, over what's loaded.
enum ActivityTypeFilter {
  all,
  stores,
  pharmacy,
  parcels;

  bool includes(ActivityKind kind) => switch (this) {
    ActivityTypeFilter.all => true,
    ActivityTypeFilter.stores =>
      kind == ActivityKind.order || kind == ActivityKind.storeRequest,
    ActivityTypeFilter.pharmacy => kind == ActivityKind.pharmacyRequest,
    ActivityTypeFilter.parcels =>
      kind == ActivityKind.parcel || kind == ActivityKind.c2cParcel,
  };

  /// Parcels come on the first page only, so paging further can't add any.
  bool get pagesFurther => this != ActivityTypeFilter.parcels;
}

sealed class OrderListState extends Equatable {
  const OrderListState();

  @override
  List<Object?> get props => [];
}

final class OrderListLoading extends OrderListState {
  const OrderListLoading();
}

/// The first page couldn't be fetched.
final class OrderListError extends OrderListState {
  final Failure failure;

  const OrderListError(this.failure);

  @override
  List<Object?> get props => [failure];
}

final class OrderListLoaded extends OrderListState {
  /// The store orders across the pages loaded — what paging counts.
  final List<OrderListEntry> orders;

  /// The cards, newest first, de-duplicated across pages.
  final List<ActivityItem> items;

  /// Orders across every page.
  final int totalSize;

  /// The last page fetched (1-based).
  final int page;
  final bool hasMore;
  final LoadMoreStatus loadMore;

  const OrderListLoaded({
    required this.orders,
    required this.totalSize,
    required this.page,
    required this.hasMore,
    List<ActivityItem>? items,
    this.loadMore = const LoadMoreIdle(),
  }) : items = items ?? const <ActivityItem>[];

  OrderListLoaded copyWith({LoadMoreStatus? loadMore}) => OrderListLoaded(
    orders: orders,
    items: items,
    totalSize: totalSize,
    page: page,
    hasMore: hasMore,
    loadMore: loadMore ?? this.loadMore,
  );

  List<ActivityItem> filtered(ActivityTypeFilter filter) =>
      filter == ActivityTypeFilter.all
      ? items
      : items
            .where((ActivityItem i) => filter.includes(i.kind))
            .toList(growable: false);

  @override
  List<Object?> get props => [orders, items, totalSize, page, hasMore, loadMore];
}

class OrdersState extends Equatable {
  final OrdersSection section;
  final ActivityTypeFilter type;
  final OrderListState running;
  final OrderListState past;

  const OrdersState({
    this.section = OrdersSection.running,
    this.type = ActivityTypeFilter.all,
    this.running = const OrderListLoading(),
    this.past = const OrderListLoading(),
  });

  OrderListState of(OrdersSection section) => switch (section) {
    OrdersSection.running => running,
    OrdersSection.past => past,
  };

  /// The list the switch shows.
  OrderListState get selected => of(section);

  OrdersState withList(OrdersSection section, OrderListState list) =>
      OrdersState(
        section: this.section,
        type: type,
        running: section == OrdersSection.running ? list : running,
        past: section == OrdersSection.past ? list : past,
      );

  OrdersState withSection(OrdersSection section) => OrdersState(
    section: section,
    type: type,
    running: running,
    past: past,
  );

  OrdersState withType(ActivityTypeFilter type) => OrdersState(
    section: section,
    type: type,
    running: running,
    past: past,
  );

  /// For the header — null until both lists have loaded.
  int? get totalOrders => switch ((running, past)) {
    (final OrderListLoaded r, final OrderListLoaded p) =>
      r.totalSize + p.totalSize,
    _ => null,
  };

  @override
  List<Object?> get props => [section, type, running, past];
}
