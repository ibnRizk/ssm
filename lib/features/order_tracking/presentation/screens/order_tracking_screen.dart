import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/maps/route_cubit.dart';
import '../../../../core/maps/route_leg.dart';
import '../../../../core/session/session_cubit.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/launch_url_method.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/courier_purchase_card.dart';
import '../../../../core/widgets/delivery_otp_card.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../../order_chat/presentation/widgets/order_chat_entry_card.dart';
import '../../../payments/domain/entities/online_payment.dart';
import '../../../payments/presentation/utils/open_payment.dart';
import '../../../payments/presentation/widgets/awaiting_payment_card.dart';
import '../../domain/entities/order_status.dart';
import '../../domain/entities/order_tracking.dart';
import '../cubit/order_tracking_cubit.dart';
import '../cubit/order_tracking_state.dart';
import '../utils/order_tracking_labels.dart';
import '../widgets/order_tracking_cancel_button.dart';
import '../widgets/order_tracking_contact_card.dart';
import '../widgets/order_tracking_items_card.dart';
import '../widgets/order_tracking_map.dart';
import '../widgets/order_tracking_status_banner.dart';
import '../widgets/order_tracking_timeline_card.dart';

/// Order tracking — pushed as a top-level route outside [MainScaffold]'s
/// shell, so no bottom navigation bar. [OrderTrackingCubit] (provided by
/// the route, per order id) polls the status while this screen is open and
/// the app is visible — polling pauses while the app is in the background.
class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key});

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => context.read<OrderTrackingCubit>().pausePolling(),
      onShow: () => context.read<OrderTrackingCubit>().resumePolling(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(
        title: Strings.orderTrackingTitle,
        onBack: () => context.pop(),
      ),
      body: SafeArea(
        child: _RouteFollower(
          child: BlocListener<OrderTrackingCubit, OrderTrackingState>(
            listenWhen: _cancellationChanged,
            listener: _announceCancellation,
            child: BlocBuilder<OrderTrackingCubit, OrderTrackingState>(
              builder: (BuildContext context, OrderTrackingState state) =>
                  switch (state) {
                    OrderTrackingLoading() => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    OrderTrackingError(:final failure) => ErrorText(
                      message: failure.userMessage,
                      onRetry: () => context.read<OrderTrackingCubit>().load(),
                    ),
                    final OrderTrackingLoaded loaded => _TrackingContent(
                      loaded,
                    ),
                  },
            ),
          ),
        ),
      ),
    );
  }

  static bool _cancellationChanged(
    OrderTrackingState previous,
    OrderTrackingState current,
  ) =>
      current is OrderTrackingLoaded &&
      previous is OrderTrackingLoaded &&
      previous.cancellation != current.cancellation;

  /// Here rather than on the cancel button: a successful cancel removes
  /// the button in the same state change.
  static void _announceCancellation(
    BuildContext context,
    OrderTrackingState state,
  ) {
    if (state is! OrderTrackingLoaded) return;
    switch (state.cancellation) {
      case CancellationDone():
        showAppSnackBar(
          context: context,
          message: Strings.orderCancelled,
          type: ToastType.success,
        );
      case CancellationFailed(:final Failure failure):
        showAppSnackBar(
          context: context,
          message: failure is ForbiddenFailure
              ? Strings.orderCancelNotAllowed
              : failure.userMessage,
          type: ToastType.error,
        );
      case CancellationIdle() || CancellationInProgress():
        break;
    }
  }
}

class _TrackingContent extends StatelessWidget {
  final OrderTrackingLoaded state;

  const _TrackingContent(this.state);

  /// Reloaded from scratch afterwards: a refresh is skipped while a poll is
  /// in flight, which would leave "Pay now" on a paid order.
  static Future<void> _pay(BuildContext context, int orderId) async {
    final OrderTrackingCubit cubit = context.read<OrderTrackingCubit>();
    await openPayment(
      context,
      PaymentRequest(subject: PaymentSubject.order, id: orderId),
    );
    if (!cubit.isClosed) await cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final OrderTrackingCubit cubit = context.read<OrderTrackingCubit>();
    final String storeName =
        state.summary.storeName ?? Strings.orderTrackingStoreLabel;
    final bool courierPurchase = state.isCourierPurchase;
    final bool awaitsPayment = state.awaitsPayment;
    final bool paidOnline = state.summary.isPaidOnline;
    final String headline = awaitsPayment
        ? Strings.paymentAwaitingTitle
        : state.status.headline(courierPurchase: courierPurchase);
    return RefreshIndicator(
      onRefresh: cubit.refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screen.w,
          AppSpacing.md.h,
          AppSpacing.screen.w,
          AppSpacing.xxl.h,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            OrderTrackingStatusBanner(
              headline: headline,
              description: awaitsPayment
                  ? Strings.paymentAwaitingOrderBody
                  : state.status.isFailed && paidOnline
                  ? Strings.orderTrackingFailedPaidOnline
                  : state.status.description(courierPurchase: courierPurchase),
              orderId: state.summary.id,
              stale: state.stale,
              waiting: state.status.isLookingForCourier,
            ),
            if (awaitsPayment) ...<Widget>[
              SizedBox(height: AppSpacing.md.h),
              AwaitingPaymentCard(
                message: Strings.paymentAwaitingOrderBody,
                onPay: () => _pay(context, state.summary.id),
              ),
            ],
            // Paid online, or delivered and the courier confirmed the cash.
            if (paidOnline ||
                (state.status == OrderStatus.delivered &&
                    state.summary.isPaid &&
                    state.summary.isCash)) ...<Widget>[
              SizedBox(height: AppSpacing.md.h),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _PaidChip(
                  paidOnline
                      ? Strings.orderTrackingPaidOnline
                      : Strings.orderTrackingPaidCash,
                ),
              ),
            ],
            if (state.showsMap) ...<Widget>[
              SizedBox(height: AppSpacing.md.h),
              const OrderTrackingMap(),
            ],
            if (state.status.needsDeliveryOtp) ...<Widget>[
              SizedBox(height: AppSpacing.lg.h),
              DeliveryOtpCard(
                otp: state.otp,
                onRequest: cubit.requestDeliveryOtp,
              ),
            ],
            if (state.status.canBeCancelled) ...<Widget>[
              SizedBox(height: AppSpacing.md.h),
              const OrderTrackingCancelButton(),
            ],
            // Rejected or cancelled (by anyone): the order is over, so
            // offer the way back instead of a dead end.
            if (state.status.isFailed) ...<Widget>[
              SizedBox(height: AppSpacing.md.h),
              AppButton(
                btnText: Strings.orderTrackingBrowseStores,
                onPressed: () => context.go(AppRoutes.home),
              ),
            ],
            // Its first step says the store has the order — not before it's
            // paid.
            if (!awaitsPayment) ...<Widget>[
              SizedBox(height: AppSpacing.lg.h),
              OrderTrackingTimelineCard(
                steps: state.status.timeline(
                  storeName,
                  courierPurchase: courierPurchase,
                ),
              ),
            ],
            SizedBox(height: AppSpacing.lg.h),
            _Contact(state: state, storeName: storeName, headline: headline),
            // Only stores chat; a pharmacy order has none behind it.
            if (!courierPurchase) _ChatEntry(state: state),
            if (courierPurchase) ...<Widget>[
              SizedBox(height: AppSpacing.lg.h),
              CourierPurchaseCard(deliveryFee: state.summary.deliveryCharge),
            ],
            if (state.lines.isNotEmpty) ...<Widget>[
              SizedBox(height: AppSpacing.lg.h),
              OrderTrackingItemsCard(
                lines: state.lines,
                deliveryCharge: state.summary.deliveryCharge,
                orderAmount: state.summary.orderAmount,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Hands the [RouteCubit] (provided by the route) each new state's leg;
/// the cubit fetches a leg's route once, however often the courier moves.
/// The order loads after the screen mounts, so no state is missed. Never
/// rebuilds [child].
class _RouteFollower extends StatelessWidget {
  final Widget child;

  const _RouteFollower({required this.child});

  static RouteLeg? _legOf(OrderTrackingState state) =>
      state is OrderTrackingLoaded ? state.routeLeg : null;

  /// What [RouteCubit.follow] reacts to: a new leg, or its start becoming
  /// known. The courier moving along the leg is neither.
  static (String?, bool) _legKey(OrderTrackingState state) {
    final RouteLeg? leg = _legOf(state);
    return (leg?.id, leg?.origin != null);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<OrderTrackingCubit, OrderTrackingState>(
      listenWhen: (OrderTrackingState previous, OrderTrackingState current) =>
          _legKey(previous) != _legKey(current),
      listener: (BuildContext context, OrderTrackingState state) =>
          context.read<RouteCubit>().follow(_legOf(state)),
      child: child,
    );
  }
}

/// "Paid online" or "Paid (cash)".
class _PaidChip extends StatelessWidget {
  final String label;

  const _PaidChip(this.label);

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.sm.w,
        vertical: AppSpacing.xxs.h,
      ),
      decoration: BoxDecoration(
        color: c.successLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.check_circle_rounded, size: 16.r, color: c.success),
          SizedBox(width: AppSpacing.xxs.w),
          Text(
            label,
            style: AppTextStyles.label(color: c.success),
          ),
        ],
      ),
    );
  }
}

/// The chat with the store. It needs an account, so a guest's order goes
/// without it.
class _ChatEntry extends StatelessWidget {
  final OrderTrackingLoaded state;

  const _ChatEntry({required this.state});

  @override
  Widget build(BuildContext context) {
    final bool signedIn = context.select<SessionCubit, bool>(
      (SessionCubit session) => session.state.isSignedIn,
    );
    if (!signedIn) return const SizedBox.shrink();
    final int orderId = state.summary.id;
    return Padding(
      padding: EdgeInsets.only(top: AppSpacing.sm.h),
      child: OrderChatEntryCard(
        orderId: orderId,
        subtitle: state.status.chatHint,
        onTap: () => context.push(AppRoutes.orderChatPath(orderId)),
      ),
    );
  }
}

/// The courier while one is on the order (no phone is shared for them),
/// otherwise the store.
class _Contact extends StatelessWidget {
  final OrderTrackingLoaded state;
  final String storeName;
  final String headline;

  const _Contact({
    required this.state,
    required this.storeName,
    required this.headline,
  });

  @override
  Widget build(BuildContext context) {
    final OrderTracking? tracking = state.tracking;
    final String? driverName = tracking?.trackingAllowed ?? false
        ? tracking?.driverName
        : null;
    if (driverName != null) {
      final DriverLocation? location = tracking?.location;
      return OrderTrackingContactCard(
        name: driverName,
        subtitle:
            '${Strings.orderTrackingCourierLabel} · '
            '${location != null && location.isFresh ? Strings.orderTrackingLocationLive : Strings.orderTrackingLocationUnavailable}',
      );
    }
    final String? phone = state.summary.storePhone;
    return OrderTrackingContactCard(
      name: storeName,
      subtitle: headline,
      onCall: phone == null
          ? null
          : () => makePhoneCall(phoneNumber: phone, context: context),
    );
  }
}
