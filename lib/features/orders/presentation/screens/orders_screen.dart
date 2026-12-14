import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_outlined_button.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../../core/widgets/load_more_footer.dart';
import '../../../cart/presentation/widgets/cart_replace_dialog.dart';
import '../../domain/entities/activity_item.dart';
import '../cubit/orders_cubit.dart';
import '../cubit/orders_state.dart';
import '../cubit/reorder_cubit.dart';
import '../cubit/reorder_state.dart';
import '../widgets/activity_card.dart';
import '../widgets/orders_filter_bar.dart';
import '../widgets/orders_header.dart';

/// Orders tab body — "My Orders": store orders, pharmacy requests and
/// parcels in one newest-first list, split into Current and Past, with
/// type chips. The bottom navigation bar and its Scaffold live in
/// [MainScaffold]. [OrdersCubit] and [ReorderCubit] are provided by the
/// route.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  /// How close to the end of the list the next page starts loading.
  static const double _loadMoreThreshold = 400;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return _ReorderListener(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => context.read<OrdersCubit>().load(),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (ScrollUpdateNotification notification) {
              if (notification.metrics.extentAfter < _loadMoreThreshold) {
                context.read<OrdersCubit>().loadMore();
              }
              return false;
            },
            child: CustomScrollView(
              // Pull-to-refresh must work even on a short list.
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screen.w,
                    AppSpacing.lg.h,
                    AppSpacing.screen.w,
                    0,
                  ),
                  sliver: SliverList.list(
                    children: <Widget>[
                      const OrdersHeader(),
                      SizedBox(height: AppSpacing.md.h),
                      AppOutlinedButton(
                        text: Strings.storeRequestsTitle,
                        icon: Icon(
                          Icons.shopping_basket_rounded,
                          color: c.secondary,
                        ),
                        textColor: c.secondary,
                        borderColor: c.secondary,
                        onPressed: () => context.push(AppRoutes.storeRequests),
                      ),
                      SizedBox(height: AppSpacing.md.h),
                      BlocSelector<OrdersCubit, OrdersState, OrdersSection>(
                        selector: (OrdersState state) => state.section,
                        builder:
                            (BuildContext context, OrdersSection section) =>
                                OrdersSectionSwitch(
                                  selected: section,
                                  onSelected: context
                                      .read<OrdersCubit>()
                                      .selectSection,
                                ),
                      ),
                      SizedBox(height: AppSpacing.sm.h),
                      BlocSelector<
                        OrdersCubit,
                        OrdersState,
                        ActivityTypeFilter
                      >(
                        selector: (OrdersState state) => state.type,
                        builder:
                            (BuildContext context, ActivityTypeFilter type) =>
                                ActivityTypeChips(
                                  selected: type,
                                  onSelected: context
                                      .read<OrdersCubit>()
                                      .selectType,
                                ),
                      ),
                      SizedBox(height: AppSpacing.xs.h),
                      Divider(color: c.border, height: 1),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screen.w,
                    AppSpacing.lg.h,
                    AppSpacing.screen.w,
                    AppSpacing.xxl.h,
                  ),
                  sliver: const _ActivityList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The selected section's cards, filtered by the type chip.
class _ActivityList extends StatelessWidget {
  const _ActivityList();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocBuilder<OrdersCubit, OrdersState>(
      buildWhen: (OrdersState previous, OrdersState current) =>
          previous.section != current.section ||
          previous.type != current.type ||
          previous.selected != current.selected,
      builder: (BuildContext context, OrdersState state) {
        return switch (state.selected) {
          final OrderListLoaded list => _loaded(context, c, state, list),
          OrderListError(:final failure) => SliverToBoxAdapter(
            child: ErrorText(
              message: failure.userMessage,
              onRetry: () => context.read<OrdersCubit>().load(),
            ),
          ),
          OrderListLoading() => SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl.h),
              child: const Center(child: CircularProgressIndicator()),
            ),
          ),
        };
      },
    );
  }

  static Widget _loaded(
    BuildContext context,
    AppColors c,
    OrdersState state,
    OrderListLoaded list,
  ) {
    final OrdersSection section = state.section;
    final List<ActivityItem> items = list.filtered(state.type);
    if (items.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.xl.h),
          child: Text(
            _emptyText(section, state.type),
            style: AppTextStyles.body(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return SliverList.separated(
      // One extra row for the load-more footer.
      itemCount: items.length + 1,
      separatorBuilder: (_, __) => SizedBox(height: AppSpacing.md.h),
      itemBuilder: (BuildContext context, int i) => i < items.length
          ? _ActivityTile(item: items[i], section: section)
          : state.type.pagesFurther
          ? LoadMoreFooter(
              status: list.loadMore,
              onRetry: () => context.read<OrdersCubit>().loadMoreOf(section),
            )
          : const SizedBox.shrink(),
    );
  }

  static String _emptyText(OrdersSection section, ActivityTypeFilter type) {
    if (type != ActivityTypeFilter.all) return Strings.ordersEmptyFiltered;
    return section == OrdersSection.running
        ? Strings.ordersCurrentEmpty
        : Strings.ordersPastEmpty;
  }
}

class _ActivityTile extends StatelessWidget {
  final ActivityItem item;
  final OrdersSection section;

  const _ActivityTile({required this.item, required this.section});

  /// Where the card leads, per kind. Null without an id to open.
  static VoidCallback? _opener(BuildContext context, ActivityItem item) {
    final int? id = item.id;
    if (id == null) return null;
    final GoRouter router = GoRouter.of(context);
    return switch (item.kind) {
      ActivityKind.order => () => router.push(AppRoutes.orderTrackingPath(id)),
      ActivityKind.pharmacyRequest => () => router.push(
        AppRoutes.pharmacyRequestPath(id),
      ),
      ActivityKind.storeRequest => () => router.push(
        AppRoutes.storeRequestPath(id),
      ),
      // The details live inside the Parcels tab, with its cubit.
      ActivityKind.parcel => () => router.go(AppRoutes.parcelDetailPath(id)),
      ActivityKind.c2cParcel => () => router.push(AppRoutes.c2cParcelPath(id)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onTap = _opener(context, item);
    // Reorder: a past store order the legacy list carries the items of.
    final bool canReorder =
        section == OrdersSection.past &&
        item.kind == ActivityKind.order &&
        item.order != null;
    if (!canReorder) {
      return ActivityCard(
        key: ValueKey<Object>(item.identity ?? item),
        item: item,
        onTap: onTap,
      );
    }
    return BlocSelector<ReorderCubit, ReorderState, bool>(
      selector: (ReorderState state) => switch (state) {
        ReorderInProgress(:final orderId) ||
        ReorderAwaitingConfirmation(:final orderId) => orderId == item.id,
        _ => false,
      },
      builder: (BuildContext context, bool reordering) => ActivityCard(
        key: ValueKey<Object>(item.identity ?? item),
        item: item,
        onTap: onTap,
        reordering: reordering,
        onReorder: () => context.read<ReorderCubit>().reorder(item.order!),
      ),
    );
  }
}

/// Carries a reorder through: asks before emptying another store's cart,
/// opens the cart once the items are in, and reports what went wrong.
/// Never rebuilds [child].
class _ReorderListener extends StatelessWidget {
  final Widget child;

  const _ReorderListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return BlocListener<ReorderCubit, ReorderState>(
      listener: (BuildContext context, ReorderState state) async {
        switch (state) {
          case ReorderAwaitingConfirmation():
            final ReorderCubit cubit = context.read<ReorderCubit>();
            final bool replace = await confirmCartReplace(
              context,
              body: Strings.ordersReorderOtherStoreBody,
            );
            if (replace) {
              await cubit.confirmReplace();
            } else {
              cubit.cancelReplace();
            }
          case ReorderSucceeded(:final skipped):
            if (skipped > 0) {
              showAppSnackBar(
                context: context,
                message: Strings.ordersReorderPartial(skipped),
                type: ToastType.info,
              );
            }
            // A fresh CartCubit there loads the cart as the server has it.
            context.push(AppRoutes.cart);
          case ReorderUnavailable():
            showAppSnackBar(
              context: context,
              message: Strings.ordersReorderUnavailable,
              type: ToastType.info,
            );
          case ReorderFailed(:final failure):
            showAppSnackBar(
              context: context,
              message: failure.userMessage,
              type: ToastType.error,
            );
          case ReorderIdle() || ReorderInProgress():
            break;
        }
      },
      child: child,
    );
  }
}
