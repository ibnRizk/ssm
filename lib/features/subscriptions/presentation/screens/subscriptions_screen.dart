import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_dimens.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../payments/domain/entities/online_payment.dart';
import '../../../payments/presentation/utils/open_payment.dart';
import '../../domain/entities/active_subscription.dart';
import '../../domain/entities/delivery_zone.dart';
import '../cubit/subscriptions_cubit.dart';
import '../cubit/subscriptions_state.dart';
import '../widgets/active_subscription_banner.dart';
import '../widgets/parcel_plans_section.dart';
import '../widgets/subscription_plans_section.dart';
import '../widgets/subscriptions_area_card.dart';
import '../widgets/subscriptions_footer_note.dart';
import '../widgets/subscriptions_header.dart';
import '../widgets/subscriptions_product_toggle.dart';

/// Subscriptions tab body. The bottom navigation bar and its Scaffold live
/// in [MainScaffold] — this widget is only the scrollable content for that
/// tab. Expects a [SubscriptionsCubit] above it (provided at the route).
class SubscriptionsScreen extends StatelessWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: _PurchaseResultListener(
        child: RefreshIndicator(
          onRefresh: () => context.read<SubscriptionsCubit>().load(),
          child: SingleChildScrollView(
            // Pull-to-refresh must work even on a short page.
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen.w,
              AppSpacing.lg.h,
              AppSpacing.screen.w,
              AppSpacing.xxl.h,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SubscriptionsHeader(),
                SizedBox(height: AppSpacing.lg.h),
                const _SubscriptionsBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Switches between loading / error / content. Rebuilds only when that
/// top-level phase changes; each loaded section selects its own slice.
class _SubscriptionsBody extends StatelessWidget {
  const _SubscriptionsBody();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SubscriptionsCubit, SubscriptionsState>(
      buildWhen: (SubscriptionsState previous, SubscriptionsState current) =>
          previous.runtimeType != current.runtimeType,
      builder: (BuildContext context, SubscriptionsState state) =>
          switch (state) {
            SubscriptionsLoaded() => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const _ProductToggle(),
                SizedBox(height: AppSpacing.lg.h),
                const _ProductBody(),
              ],
            ),
            SubscriptionsError(:final failure) => ErrorText(
              message: failure.userMessage,
              onRetry: () => context.read<SubscriptionsCubit>().load(),
            ),
            SubscriptionsInitial() || SubscriptionsLoading() => Padding(
              padding: EdgeInsets.only(top: AppSpacing.xxl.h),
              child: const Center(child: CircularProgressIndicator()),
            ),
          },
    );
  }
}

class _ProductToggle extends StatelessWidget {
  const _ProductToggle();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      SubscriptionsCubit,
      SubscriptionsState,
      SubscriptionProduct
    >(
      selector: (SubscriptionsState state) => state is SubscriptionsLoaded
          ? state.product
          : SubscriptionProduct.delivery,
      builder: (BuildContext context, SubscriptionProduct product) =>
          SubscriptionsProductToggle(
            selected: product,
            onChanged: context.read<SubscriptionsCubit>().selectProduct,
          ),
    );
  }
}

/// The selected product's sections. Rebuilds only when the product
/// switches; each section selects its own slice.
class _ProductBody extends StatelessWidget {
  const _ProductBody();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      SubscriptionsCubit,
      SubscriptionsState,
      SubscriptionProduct
    >(
      selector: (SubscriptionsState state) => state is SubscriptionsLoaded
          ? state.product
          : SubscriptionProduct.delivery,
      builder: (BuildContext context, SubscriptionProduct product) =>
          switch (product) {
            SubscriptionProduct.delivery => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const _ActiveBanner(),
                const _AreaCard(),
                SizedBox(height: AppSpacing.lg.h),
                const SubscriptionPlansSection(),
                SizedBox(height: AppSpacing.lg.h),
                const SubscriptionsFooterNote(),
              ],
            ),
            SubscriptionProduct.parcels => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const _ParcelBalances(),
                const _AreaCard(),
                SizedBox(height: AppSpacing.lg.h),
                const ParcelPlansSection(),
                SizedBox(height: AppSpacing.lg.h),
                const SubscriptionsFooterNote(forParcels: true),
              ],
            ),
          },
    );
  }
}

/// One banner per active parcel plan, with its remaining deliveries.
class _ParcelBalances extends StatelessWidget {
  const _ParcelBalances();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      SubscriptionsCubit,
      SubscriptionsState,
      List<ActiveSubscription>
    >(
      selector: (SubscriptionsState state) => state is SubscriptionsLoaded
          ? state.parcelSubscriptions
          : const <ActiveSubscription>[],
      builder: (BuildContext context, List<ActiveSubscription> subscriptions) =>
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final ActiveSubscription subscription in subscriptions)
                Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.md.h),
                  child: ActiveSubscriptionBanner(
                    key: ValueKey<int>(subscription.id),
                    subscription: subscription,
                  ),
                ),
            ],
          ),
    );
  }
}

class _ActiveBanner extends StatelessWidget {
  const _ActiveBanner();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      SubscriptionsCubit,
      SubscriptionsState,
      ActiveSubscription?
    >(
      selector: (SubscriptionsState state) =>
          state is SubscriptionsLoaded ? state.current : null,
      builder: (BuildContext context, ActiveSubscription? current) =>
          current == null
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md.h),
              child: ActiveSubscriptionBanner(subscription: current),
            ),
    );
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      SubscriptionsCubit,
      SubscriptionsState,
      (List<DeliveryZone>, int?)
    >(
      selector: (SubscriptionsState state) => state is SubscriptionsLoaded
          ? (state.zones, state.selectedZoneId)
          : (const <DeliveryZone>[], null),
      builder: (BuildContext context, (List<DeliveryZone>, int?) slice) =>
          SubscriptionsAreaCard(
            zones: slice.$1,
            selectedZoneId: slice.$2,
            onSelected: (int zoneId) =>
                context.read<SubscriptionsCubit>().selectZone(zoneId),
          ),
    );
  }
}

/// One-shot feedback for a purchase intent, and its online payment. Never
/// rebuilds [child].
class _PurchaseResultListener extends StatelessWidget {
  final Widget child;

  const _PurchaseResultListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return BlocListener<SubscriptionsCubit, SubscriptionsState>(
      listenWhen: (SubscriptionsState previous, SubscriptionsState current) =>
          current is SubscriptionsLoaded &&
          (previous is! SubscriptionsLoaded ||
              previous.purchase != current.purchase),
      listener: (BuildContext context, SubscriptionsState state) {
        switch ((state as SubscriptionsLoaded).purchase) {
          case PurchaseAwaitingPayment(:final int subscriptionId):
            _payOnline(context, subscriptionId);
          case PurchasePaid():
            showAppSnackBar(
              context: context,
              message: Strings.subscriptionsActivated,
              type: ToastType.success,
            );
          case PurchasePendingApproval():
            showAppSnackBar(
              context: context,
              message: Strings.subscriptionsPendingApproval,
              type: ToastType.success,
              duration: const Duration(seconds: 5),
            );
          case PurchaseFailed(:final failure):
            showAppSnackBar(
              context: context,
              message: failure.userMessage,
              type: ToastType.error,
            );
          case PurchaseIdle() || PurchaseInProgress():
            break;
        }
      },
      child: child,
    );
  }

  static Future<void> _payOnline(
    BuildContext context,
    int subscriptionId,
  ) async {
    final SubscriptionsCubit cubit = context.read<SubscriptionsCubit>();
    final PaymentResult result = await openPayment(
      context,
      PaymentRequest(subject: PaymentSubject.subscription, id: subscriptionId),
    );
    await cubit.onPaymentEnded(
      subscriptionId,
      paid: result.isPaid,
      settled:
          result.isPaid || result.outcome == PaymentOutcome.notPayable,
    );
  }
}
