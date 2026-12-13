import 'package:equatable/equatable.dart';

import '../../../../core/utils/localized_text.dart';
import 'order_list_entry.dart';

/// What a "My Orders" card is about.
enum ActivityKind {
  /// A store order.
  order,
  pharmacyRequest,

  /// A request to a store whose category takes requests (priced by it).
  storeRequest,

  /// An admin-created warehouse parcel.
  parcel,

  /// A door-to-door parcel the customer sent or receives.
  c2cParcel,
}

/// One card of the unified "My Orders" feed (`feed` in `running-orders` /
/// `order/list`): a store order, a pharmacy request or a parcel.
class ActivityItem extends Equatable {
  final ActivityKind kind;

  /// The record's id, for its details screen — from `id` / `entity_id`, or
  /// the trailing number of [detailsPath]. Null when none was usable.
  final int? id;
  final String? title;

  /// The customer-facing reference, e.g. `100089` or `C2C-261112-MPZXNA`.
  final String? reference;

  /// The raw status, e.g. `pending_merchant`, `OUT_FOR_DELIVERY`.
  final String? status;

  /// The server's ready wording of [status] ("قيد التوصيل").
  final LocalizedText? statusLabel;

  /// Still in progress (the "current" tab), as the server decided.
  final bool isCurrent;
  final double? amount;
  final String currency;
  final int? itemsCount;
  final DateTime? createdAt;

  /// The server's hint at which screen opens it, e.g. `/orders/100089`.
  final String? detailsPath;

  /// For a store order: the order as the legacy list has it — its store
  /// kind for the icon, its items for Reorder.
  final OrderListEntry? order;

  const ActivityItem({
    required this.kind,
    this.id,
    this.title,
    this.reference,
    this.status,
    this.statusLabel,
    this.isCurrent = false,
    this.amount,
    this.currency = 'SAR',
    this.itemsCount,
    this.createdAt,
    this.detailsPath,
    this.order,
  });

  /// A store order the server sent no feed entry for (an older backend).
  factory ActivityItem.fromOrder(OrderListEntry order, {bool? isCurrent}) =>
      ActivityItem(
        kind: ActivityKind.order,
        id: order.id,
        title: order.storeName,
        reference: '${order.id}',
        isCurrent:
            isCurrent ??
            switch (order.status) {
              OrderListStatus.delivered ||
              OrderListStatus.cancelled ||
              OrderListStatus.refunded => false,
              _ => true,
            },
        amount: order.orderAmount,
        itemsCount:
            order.itemCount ??
            (order.items.isEmpty ? null : order.items.length),
        createdAt: order.createdAt,
        order: order,
      );

  /// What de-duplicates pages: the same record twice is one card. Items
  /// without an id are never merged.
  (ActivityKind, int)? get identity => id == null ? null : (kind, id!);

  ActivityItem withOrder(OrderListEntry? order) => order == null
      ? this
      : ActivityItem(
          kind: kind,
          id: id,
          title: title ?? order.storeName,
          reference: reference,
          status: status,
          statusLabel: statusLabel,
          isCurrent: isCurrent,
          amount: amount ?? order.orderAmount,
          currency: currency,
          itemsCount: itemsCount ?? order.itemCount,
          createdAt: createdAt ?? order.createdAt,
          detailsPath: detailsPath,
          order: order,
        );

  @override
  List<Object?> get props => [
    kind,
    id,
    title,
    reference,
    status,
    statusLabel,
    isCurrent,
    amount,
    currency,
    itemsCount,
    createdAt,
    detailsPath,
    order,
  ];
}

/// One page of `running-orders` or `order/list`.
class OrdersPage extends Equatable {
  /// The legacy `orders` — what [totalSize] counts and pages by.
  final List<OrderListEntry> orders;

  /// The unified, newest-first `feed` — orders, pharmacy requests and (on
  /// page 1 only) parcels. Built from [orders] when the server sent none.
  final List<ActivityItem> feed;

  /// Orders across every page.
  final int totalSize;

  const OrdersPage({
    required this.orders,
    required this.feed,
    required this.totalSize,
  });

  /// A page without a feed: one card per order.
  factory OrdersPage.ordersOnly(
    List<OrderListEntry> orders, {
    required int totalSize,
  }) => OrdersPage(
    orders: orders,
    feed: orders.map(ActivityItem.fromOrder).toList(growable: false),
    totalSize: totalSize,
  );

  /// Whether more orders remain after [loadedOrders]. An empty page ends
  /// the list even if [totalSize] disagrees, so a miscount can't loop.
  bool hasMoreAfter(int loadedOrders) =>
      orders.isNotEmpty && loadedOrders < totalSize;

  @override
  List<Object?> get props => [orders, feed, totalSize];
}
