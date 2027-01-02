import 'package:equatable/equatable.dart';

import '../../../../core/delivery_otp/delivery_otp.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/route_leg.dart';
import '../../domain/entities/order_route_leg.dart';
import '../../domain/entities/order_status.dart';
import '../../domain/entities/order_tracking.dart';

export '../../../../core/delivery_otp/delivery_otp.dart';

sealed class OrderTrackingState extends Equatable {
  const OrderTrackingState();

  @override
  List<Object?> get props => [];
}

final class OrderTrackingLoading extends OrderTrackingState {
  const OrderTrackingLoading();
}

/// The order itself couldn't be loaded ([NotFoundFailure]: not the
/// customer's, or gone).
final class OrderTrackingError extends OrderTrackingState {
  final Failure failure;

  const OrderTrackingError(this.failure);

  @override
  List<Object?> get props => [failure];
}

final class OrderTrackingLoaded extends OrderTrackingState {
  final OrderSummary summary;
  final List<OrderLine> lines;

  /// The latest live tracking; null until it first loads.
  final OrderTracking? tracking;
  final OrderStatus status;
  final DeliveryOtpState otp;

  /// The customer's cancel request, if any — see [OrderStatus.canBeCancelled].
  final OrderCancellation cancellation;

  /// The last status refresh failed — [status] may be behind. Polling
  /// keeps trying.
  final bool stale;

  const OrderTrackingLoaded({
    required this.summary,
    required this.lines,
    required this.status,
    this.tracking,
    this.otp = const OtpIdle(),
    this.cancellation = const CancellationIdle(),
    this.stale = false,
  });

  OrderTrackingLoaded copyWith({
    OrderSummary? summary,
    OrderTracking? tracking,
    OrderStatus? status,
    DeliveryOtpState? otp,
    OrderCancellation? cancellation,
    bool? stale,
  }) => OrderTrackingLoaded(
    summary: summary ?? this.summary,
    lines: lines,
    tracking: tracking ?? this.tracking,
    status: status ?? this.status,
    otp: otp ?? this.otp,
    cancellation: cancellation ?? this.cancellation,
    stale: stale ?? this.stale,
  );

  /// The store hasn't got the order: it's to be paid online and isn't yet.
  bool get awaitsPayment =>
      status == OrderStatus.pendingMerchant && summary.awaitsOnlinePayment;

  /// A pharmacy request's order: it has no lines, and its amount is the
  /// delivery fee alone — the courier buys the medicine and is paid back
  /// per the pharmacy's invoice.
  bool get isCourierPurchase {
    final double? amount = summary.orderAmount;
    return lines.isEmpty &&
        amount != null &&
        amount > 0 &&
        amount == summary.deliveryCharge;
  }

  /// The store: the live view's pickup first, the order's store as a
  /// fallback.
  GeoPoint? get mapStore => tracking?.pickup ?? summary.storeLocation;

  GeoPoint? get mapDestination => summary.destination;

  /// The courier's position while the server shares it (only while a
  /// courier is on the order).
  GeoPoint? get courierPoint {
    final OrderTracking? live = tracking;
    if (live == null || !live.trackingAllowed) return null;
    return live.location?.point;
  }

  /// A courier is on the road and there's something to put on a map.
  bool get showsMap =>
      orderHasCourierOnTheWay(status) &&
      (mapStore != null || mapDestination != null || courierPoint != null);

  /// The stretch to draw a road route for — see [orderRouteLeg].
  RouteLeg? get routeLeg => orderRouteLeg(
    status: status,
    store: mapStore,
    destination: mapDestination,
    courier: courierPoint,
  );

  @override
  List<Object?> get props => [
    summary,
    lines,
    tracking,
    status,
    otp,
    cancellation,
    stale,
  ];
}

sealed class OrderCancellation extends Equatable {
  const OrderCancellation();

  @override
  List<Object?> get props => [];
}

final class CancellationIdle extends OrderCancellation {
  const CancellationIdle();
}

final class CancellationInProgress extends OrderCancellation {
  const CancellationInProgress();
}

/// The order is cancelled — the screen confirms it once.
final class CancellationDone extends OrderCancellation {
  const CancellationDone();
}

/// Refused ([ForbiddenFailure]: the merchant already accepted) or not
/// sent. The order stays as it is.
final class CancellationFailed extends OrderCancellation {
  final Failure failure;

  const CancellationFailed(this.failure);

  @override
  List<Object?> get props => [failure];
}
