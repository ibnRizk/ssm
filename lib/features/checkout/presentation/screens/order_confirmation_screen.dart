import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/delivery/widgets/delivery_point_card.dart';
import '../../../../core/delivery/widgets/recipient_sheet.dart';
import '../../../../core/location/geo_point.dart';
import '../../../../core/maps/map_place.dart';
import '../../../../core/maps/widgets/map_pin_picker_sheet.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../../cart/domain/entities/cart.dart';
import '../../../cart/presentation/cubit/cart_cubit.dart';
import '../../../cart/presentation/cubit/cart_state.dart';
import '../../../payments/domain/entities/online_payment.dart';
import '../../../payments/presentation/cubit/payment_availability_cubit.dart';
import '../../../payments/presentation/utils/open_payment.dart';
import '../../domain/entities/order_quote.dart';
import '../../domain/entities/order_request.dart';
import '../../domain/repos/checkout_repository.dart';
import '../cubit/checkout_cubit.dart';
import '../cubit/checkout_state.dart';
import '../utils/checkout_messages.dart';
import '../widgets/order_confirmation_payment_card.dart';
import '../widgets/order_confirmation_summary_card.dart';

/// Checkout — pushed as a top-level route outside [MainScaffold]'s shell,
/// same treatment as Cart and Store Details, so no bottom navigation bar.
///
/// Reads the [CartCubit] the Cart screen handed over (see
/// `AppRoutes.orderConfirmation`) and its own [CheckoutCubit] for the
/// address and the placing. Once the order is placed, the flow restarts
/// from Home with tracking on top, so Back never returns to a spent cart.
class OrderConfirmationScreen extends StatelessWidget {
  const OrderConfirmationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(
        title: Strings.orderConfirmationTitle,
        onBack: () => context.pop(),
      ),
      body: SafeArea(
        child: _CheckoutFeedbackListener(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.screen.w,
              AppSpacing.md.h,
              AppSpacing.screen.w,
              AppSpacing.xxl.h,
            ),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.stretch,
              children: <Widget>[
                _SectionTitle(
                  Strings
                      .orderConfirmationAddressSectionTitle,
                ),
                const _DeliverySection(),
                SizedBox(height: AppSpacing.lg.h),
                _SectionTitle(
                  Strings
                      .orderConfirmationPaymentSectionTitle,
                ),
                const _PaymentSection(),
                SizedBox(height: AppSpacing.lg.h),
                _SectionTitle(
                  Strings
                      .orderConfirmationSummarySectionTitle,
                ),
                BlocSelector<
                  CheckoutCubit,
                  CheckoutState,
                  CheckoutQuote
                >(
                  selector: (CheckoutState state) =>
                      state.quote,
                  builder:
                      (
                        BuildContext context,
                        CheckoutQuote quote,
                      ) => OrderConfirmationSummaryCard(
                        quote: quote,
                        onRetry: () => context
                            .read<CheckoutCubit>()
                            .retryQuote(),
                        onBackToStore: _backToStoreAction(
                          context,
                        ),
                      ),
                ),
                SizedBox(height: AppSpacing.lg.h),
                const _PlaceOrderButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Back to the store the cart is from — Home with the store on top, so Back
/// from there returns to Home rather than to a checkout that can't proceed.
/// Null while the cart's store isn't known.
VoidCallback? _backToStoreAction(BuildContext context) {
  final CartState cart = context.read<CartCubit>().state;
  final int? storeId = cart is CartLoaded
      ? cart.cart.lines
            .map((CartLine l) => l.storeId)
            .nonNulls
            .firstOrNull
      : null;
  if (storeId == null) return null;
  return () => GoRouter.of(context)
    ..go(AppRoutes.home)
    ..push(AppRoutes.storeDetailsPath(storeId));
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.sm.h),
      child: Text(
        text,
        style: AppTextStyles.body(
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

class _DeliverySection extends StatelessWidget {
  const _DeliverySection();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CheckoutCubit, CheckoutState>(
      buildWhen:
          (CheckoutState previous, CheckoutState current) =>
              previous.delivery != current.delivery ||
              previous.recipient != current.recipient,
      builder: (BuildContext context, CheckoutState state) {
        final CheckoutCubit cubit = context
            .read<CheckoutCubit>();
        return DeliveryPointCard(
          status: state.delivery,
          recipient: state.recipient,
          onUseCurrentLocation: cubit.useCurrentLocation,
          onPickOnMap: () => _pickOnMap(
            context,
            state.deliveryPoint?.location,
          ),
          onChangeRecipient: () =>
              _changeRecipient(context, state.recipient),
        );
      },
    );
  }

  /// Opens on the current spot, so a small correction is a small drag.
  Future<void> _pickOnMap(
    BuildContext context,
    GeoPoint? initial,
  ) async {
    final CheckoutCubit cubit = context
        .read<CheckoutCubit>();
    final ResolvedPlace? place =
        await MapPinPickerSheet.show(
          context,
          initial: initial,
        );
    if (place != null) await cubit.usePin(place.point);
  }

  Future<void> _changeRecipient(
    BuildContext context,
    DeliveryRecipient? current,
  ) async {
    final CheckoutCubit cubit = context
        .read<CheckoutCubit>();
    final RecipientChoice? choice =
        await RecipientSheet.show(
          context,
          initial: current,
        );
    if (choice != null) {
      cubit.setRecipient(choice.recipient);
    }
  }
}

class _PaymentSection extends StatelessWidget {
  const _PaymentSection();

  @override
  Widget build(BuildContext context) {
    final bool offered = context.watch<PaymentAvailabilityCubit>().state;
    return BlocSelector<CheckoutCubit, CheckoutState, (bool, bool)>(
      selector: (CheckoutState state) => (state.canPayOnline, state.paysOnline),
      builder: (BuildContext context, (bool, bool) slice) =>
          OrderConfirmationPaymentCard(
            onlineOffered: offered && slice.$1,
            online: slice.$2,
            onChanged: context.read<CheckoutCubit>().setPaymentMethod,
          ),
    );
  }
}

class _PlaceOrderButton extends StatelessWidget {
  const _PlaceOrderButton();

  @override
  Widget build(BuildContext context) {
    final bool placing = context
        .select<CheckoutCubit, bool>(
          (CheckoutCubit cubit) => cubit.state.placing,
        );
    // Never without the server's total on screen.
    final bool quoted = context.select<CheckoutCubit, bool>(
      (CheckoutCubit cubit) =>
          cubit.state.quote is CheckoutQuoteReady,
    );
    final bool online = context.select<CheckoutCubit, bool>(
      (CheckoutCubit cubit) => cubit.state.paysOnline,
    );
    // Only a settled cart can be ordered: none still loading, no line
    // mid-change.
    final bool cartReady = context.select<CartCubit, bool>(
      (CartCubit cubit) => switch (cubit.state) {
        CartLoaded(
          :final busyLineIds,
          :final addingItemIds,
        ) =>
          busyLineIds.isEmpty && addingItemIds.isEmpty,
        _ => false,
      },
    );
    return AppButton(
      btnText: online
          ? Strings.orderConfirmationConfirmOnlineButton
          : Strings.orderConfirmationConfirmButton,
      isLoading: placing,
      onPressed: cartReady && quoted
          ? () {
              final CartState cart = context
                  .read<CartCubit>()
                  .state;
              if (cart is CartLoaded) {
                context.read<CheckoutCubit>().placeOrder(
                  cart.cart,
                );
              }
            }
          : null,
    );
  }
}

/// Feeds the cart to the [CheckoutCubit] for quoting — now, and whenever it
/// settles into new content. Snackbars for notices; on a placed order, the
/// payment (or, for cash, the confirmed total), then Home with tracking on
/// top.
class _CheckoutFeedbackListener extends StatefulWidget {
  final Widget child;

  const _CheckoutFeedbackListener({required this.child});

  @override
  State<_CheckoutFeedbackListener> createState() =>
      _CheckoutFeedbackListenerState();
}

class _CheckoutFeedbackListenerState
    extends State<_CheckoutFeedbackListener> {
  @override
  void initState() {
    super.initState();
    _syncCart(context.read<CartCubit>().state);
  }

  /// Only a settled cart — none loading, no line mid-change.
  static Cart? _settled(CartState state) => switch (state) {
    CartLoaded(
      :final cart,
      :final busyLineIds,
      :final addingItemIds,
    )
        when busyLineIds.isEmpty && addingItemIds.isEmpty =>
      cart,
    _ => null,
  };

  void _syncCart(CartState state) {
    if (_settled(state) case final Cart cart) {
      context.read<CheckoutCubit>().updateCart(cart);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<CartCubit, CartState>(
          listenWhen:
              (CartState previous, CartState current) =>
                  _settled(current) != null &&
                  _settled(current) != _settled(previous),
          listener: (_, CartState state) =>
              _syncCart(state),
        ),
        BlocListener<CheckoutCubit, CheckoutState>(
          listenWhen:
              (
                CheckoutState previous,
                CheckoutState current,
              ) =>
                  current.notice != null &&
                  previous.notice != current.notice,
          listener: (BuildContext context, CheckoutState state) {
            final CheckoutNotice notice = state.notice!;
            final VoidCallback? backToStore =
                _backToStoreAction(context);
            // The store stopped taking orders between the quote and now:
            // the server's message, and the way back to the store.
            if (notice case CheckoutFailed(:final failure)
                when backToStore != null &&
                    isStoreUnavailableRefusal(failure)) {
              _showStoreUnavailable(
                context,
                notice.message,
                backToStore,
              );
              return;
            }
            showAppSnackBar(
              context: context,
              message: notice.message,
              type: ToastType.error,
            );
          },
        ),
        BlocListener<CheckoutCubit, CheckoutState>(
          listenWhen:
              (
                CheckoutState previous,
                CheckoutState current,
              ) =>
                  previous.placedOrder == null &&
                  current.placedOrder != null,
          listener:
              (BuildContext context, CheckoutState state) {
                final PlacedOrder order =
                    state.placedOrder!;
                if (state.paysOnline) {
                  _payOnline(context, order.id);
                  return;
                }
                final String? total = _confirmedTotal(
                  state,
                );
                showAppSnackBar(
                  context: context,
                  message: total == null
                      ? Strings.checkoutOrderPlaced
                      : Strings.checkoutOrderPlacedTotal(
                          total,
                        ),
                  type: ToastType.success,
                );
                _openTracking(context, order.id);
              },
        ),
      ],
      child: widget.child,
    );
  }

  /// The order exists now whatever happens to the payment, so this always
  /// ends on its tracking — which offers "Pay now" while it's unpaid.
  static Future<void> _payOnline(BuildContext context, int orderId) async {
    await openPayment(
      context,
      PaymentRequest(subject: PaymentSubject.order, id: orderId),
    );
    if (context.mounted) _openTracking(context, orderId);
  }

  static void _openTracking(BuildContext context, int orderId) =>
      GoRouter.of(context)
        ..go(AppRoutes.home)
        ..push(AppRoutes.orderTrackingPath(orderId));

  static Future<void> _showStoreUnavailable(
    BuildContext context,
    String message,
    VoidCallback backToStore,
  ) async {
    final bool? back = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(Strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(Strings.checkoutBackToStore),
          ),
        ],
      ),
    );
    if (back ?? false) backToStore();
  }

  /// The placed order's own total; the quote's if the answer left it out.
  static String? _confirmedTotal(CheckoutState state) {
    if (state.quote case CheckoutQuoteReady(
      :final OrderQuote quote,
    )) {
      final double total =
          state.placedOrder?.totalAmount ?? quote.total;
      return '${formatAmount(total)} ${currencySymbol(quote.currency)}';
    }
    return null;
  }
}
