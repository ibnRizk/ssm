import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_outlined_button.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../../../core/widgets/tinted_note.dart';
import '../../../payments/domain/entities/online_payment.dart';
import '../../../payments/presentation/cubit/payment_availability_cubit.dart';
import '../../../payments/presentation/utils/open_payment.dart';
import '../../domain/entities/store_request_details.dart';
import '../cubit/store_request_cubit.dart';
import '../cubit/store_request_state.dart';
import '../utils/store_request_labels.dart';
import '../widgets/store_quote_card.dart';

/// One store request: where it stands, what was asked, the store's quote,
/// and the customer's choices — Accept / Reject while quoted, Cancel while
/// pending. Pushed from "My Orders", a notification or the sent dialog.
class StoreRequestScreen extends StatelessWidget {
  const StoreRequestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final int id = context.read<StoreRequestCubit>().requestId;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(
        title: Strings.storeRequestDetailsTitle('$id'),
        onBack: () => context.pop(),
      ),
      body: SafeArea(
        child: _NoticeListener(
          child: BlocBuilder<StoreRequestCubit, StoreRequestState>(
            buildWhen:
                (StoreRequestState previous, StoreRequestState current) =>
                    previous.runtimeType != current.runtimeType ||
                    current is StoreRequestError,
            builder: (BuildContext context, StoreRequestState state) =>
                switch (state) {
                  StoreRequestLoading() => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  StoreRequestError(:final failure) => ErrorText(
                    message: failure.userMessage,
                    onRetry: () => context.read<StoreRequestCubit>().load(),
                  ),
                  StoreRequestLoaded() => const _Content(),
                },
          ),
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content();

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => context.read<StoreRequestCubit>().refresh(),
      child:
          BlocSelector<
            StoreRequestCubit,
            StoreRequestState,
            StoreRequestDetails?
          >(
            selector: (StoreRequestState state) =>
                state is StoreRequestLoaded ? state.request : null,
            builder: (BuildContext context, StoreRequestDetails? request) {
              if (request == null) return const SizedBox.shrink();
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screen.w,
                  AppSpacing.md.h,
                  AppSpacing.screen.w,
                  AppSpacing.xxl.h,
                ),
                children: <Widget>[
                  _StatusBanner(request: request),
                  if (request.orderId case final int orderId) ...<Widget>[
                    SizedBox(height: AppSpacing.md.h),
                    AppButton(
                      btnText: Strings.ordersTrackButton,
                      onPressed: () =>
                          context.push(AppRoutes.orderTrackingPath(orderId)),
                    ),
                  ],
                  SizedBox(height: AppSpacing.lg.h),
                  _RequestCard(request: request),
                  if (request.hasQuote) ...<Widget>[
                    SizedBox(height: AppSpacing.lg.h),
                    StoreQuoteCard(request: request),
                  ],
                  if (request.awaitsCustomer || request.canCancel) ...<Widget>[
                    SizedBox(height: AppSpacing.lg.h),
                    _Actions(request: request),
                  ],
                ],
              );
            },
          ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final StoreRequestDetails request;

  const _StatusBanner({required this.request});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (Color background, Color foreground) = request.status.colors(c);
    final String? reason = request.status == StoreRequestStatus.rejected
        ? request.rejectionReason
        : null;
    return Container(
      padding: EdgeInsets.all(AppSpacing.md.r),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(request.status.icon, color: foreground, size: 28.r),
          SizedBox(width: AppSpacing.sm.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  request.statusText,
                  style: AppTextStyles.title(color: foreground),
                ),
                SizedBox(height: AppSpacing.xxs.h),
                Text(
                  reason ?? request.status.description,
                  style: AppTextStyles.body(color: c.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final StoreRequestDetails request;

  const _RequestCard({required this.request});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      decoration: AppDecorations.card(c),
      padding: EdgeInsets.all(AppSpacing.md.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            Strings.storeRequestYourRequest,
            style: AppTextStyles.titleSmall(color: c.textPrimary),
          ),
          if (request.storeName case final String name)
            _IconLine(icon: Icons.storefront_rounded, text: name),
          if (request.deliveryAddress case final String address)
            _IconLine(icon: Icons.location_on_outlined, text: address),
          if (request.requestText case final String text) ...<Widget>[
            SizedBox(height: AppSpacing.sm.h),
            Text(text, style: AppTextStyles.body(color: c.textPrimary)),
          ],
          if (request.photoIndexes.isNotEmpty) ...<Widget>[
            SizedBox(height: AppSpacing.md.h),
            const _Photos(),
          ],
        ],
      ),
    );
  }
}

class _IconLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _IconLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Padding(
      padding: EdgeInsets.only(top: AppSpacing.xs.h),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18.r, color: c.secondary),
          SizedBox(width: AppSpacing.xxs.w),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.body(color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// The attached photos, fetched with the customer's token.
class _Photos extends StatelessWidget {
  const _Photos();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<
      StoreRequestCubit,
      StoreRequestState,
      StoreRequestPhotos
    >(
      selector: (StoreRequestState state) => state is StoreRequestLoaded
          ? state.photos
          : const StoreRequestPhotosNotLoaded(),
      builder: (BuildContext context, StoreRequestPhotos photos) {
        final double size = 96.r;
        return switch (photos) {
          StoreRequestPhotosNotLoaded() ||
          StoreRequestPhotosLoading() => SizedBox(
            height: size,
            child: const Center(child: CircularProgressIndicator()),
          ),
          StoreRequestPhotosFailed() => ErrorText(
            message: Strings.storeRequestPhotosFailed,
            margin: EdgeInsets.zero,
            onRetry: () => context.read<StoreRequestCubit>().loadPhotos(),
          ),
          StoreRequestPhotosReady(:final List<Uint8List> images) => Wrap(
            spacing: AppSpacing.sm.w,
            runSpacing: AppSpacing.sm.h,
            children: <Widget>[
              for (final Uint8List bytes in images)
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md.r),
                  child: ColoredBox(
                    color: c.background,
                    child: Image.memory(
                      bytes,
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      cacheWidth:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                    ),
                  ),
                ),
            ],
          ),
        };
      },
    );
  }
}

/// Pay online / Accept for cash / Reject while quoted; Cancel while
/// pending. All lock while any answer is on its way, and the quote's other
/// answers while an online payment is unconfirmed.
class _Actions extends StatelessWidget {
  final StoreRequestDetails request;

  const _Actions({required this.request});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool offersOnline =
        context.watch<PaymentAvailabilityCubit>().state &&
        (request.total ?? 1) > 0;
    return BlocSelector<
      StoreRequestCubit,
      StoreRequestState,
      (StoreRequestAction, bool)
    >(
      selector: (StoreRequestState state) => state is StoreRequestLoaded
          ? (state.action, state.paymentUnconfirmed)
          : (StoreRequestAction.none, false),
      builder: (BuildContext context, (StoreRequestAction, bool) slice) {
        final (StoreRequestAction action, bool unconfirmed) = slice;
        final bool busy = action != StoreRequestAction.none;
        final StoreRequestCubit cubit = context.read<StoreRequestCubit>();
        if (request.canCancel) {
          return AppOutlinedButton(
            text: action == StoreRequestAction.cancelling
                ? Strings.loading
                : Strings.storeRequestCancel,
            textColor: c.error,
            borderColor: c.error,
            onPressed: busy
                ? null
                : () => _confirm(
                    context,
                    title: Strings.storeRequestCancelTitle,
                    body: Strings.storeRequestCancelBody,
                    action: Strings.storeRequestCancel,
                    onConfirmed: cubit.cancel,
                  ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (unconfirmed) ...<Widget>[
              TintedNote(
                text: Strings.storeRequestPaymentUnconfirmed,
                backgroundColor: c.warningLight,
                textColor: c.textPrimary,
              ),
              SizedBox(height: AppSpacing.sm.h),
            ],
            if (offersOnline) ...<Widget>[
              AppButton(
                btnText: Strings.paymentMethodOnline,
                onPressed: busy ? null : () => _payOnline(context, cubit),
              ),
              SizedBox(height: AppSpacing.sm.h),
              AppOutlinedButton(
                text: action == StoreRequestAction.accepting
                    ? Strings.loading
                    : Strings.storeRequestAcceptCash,
                onPressed: busy || unconfirmed ? null : cubit.acceptQuote,
              ),
            ] else
              AppButton(
                btnText: Strings.storeRequestAccept,
                isLoading: action == StoreRequestAction.accepting,
                onPressed: busy || unconfirmed ? null : cubit.acceptQuote,
              ),
            SizedBox(height: AppSpacing.sm.h),
            AppOutlinedButton(
              text: action == StoreRequestAction.rejecting
                  ? Strings.loading
                  : Strings.storeRequestReject,
              textColor: c.error,
              borderColor: c.error,
              onPressed: busy || unconfirmed
                  ? null
                  : () => _confirmReject(context, cubit),
            ),
          ],
        );
      },
    );
  }

  /// Straight from the quote, without accepting it first — see
  /// [StoreRequestCubit.acceptQuote].
  static Future<void> _payOnline(
    BuildContext context,
    StoreRequestCubit cubit,
  ) async {
    final PaymentResult result = await openPayment(
      context,
      PaymentRequest(
        subject: PaymentSubject.storeRequest,
        id: cubit.requestId,
      ),
    );
    await cubit.onPaymentEnded(
      unconfirmed: result.outcome == PaymentOutcome.unconfirmed,
      orderId: result.isPaid ? result.orderId : null,
    );
  }

  static Future<void> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
    required Future<void> Function() onConfirmed,
  }) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(Strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await onConfirmed();
  }

  /// Asks before rejecting, with an optional reason for the store.
  static Future<void> _confirmReject(
    BuildContext context,
    StoreRequestCubit cubit,
  ) async {
    final ({String reason})? answer = await showDialog<({String reason})>(
      context: context,
      builder: (_) => const RejectQuoteDialog(),
    );
    if (answer != null) await cubit.rejectQuote(reason: answer.reason);
  }
}

/// "Reject the price?" with an optional reason. Pops `(reason: …)` when
/// confirmed (the reason may be blank), null when dismissed.
class RejectQuoteDialog extends StatefulWidget {
  /// The backend's limit for a note.
  static const int maxReasonLength = 500;

  const RejectQuoteDialog({super.key});

  @override
  State<RejectQuoteDialog> createState() => _RejectQuoteDialogState();
}

class _RejectQuoteDialogState extends State<RejectQuoteDialog> {
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(Strings.storeRequestRejectTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(Strings.storeRequestRejectBody),
          SizedBox(height: AppSpacing.sm.h),
          TextField(
            controller: _reason,
            maxLength: RejectQuoteDialog.maxReasonLength,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: Strings.storeRequestRejectReasonHint,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(Strings.cancel),
        ),
        TextButton(
          onPressed: () =>
              Navigator.pop(context, (reason: _reason.text.trim())),
          child: Text(Strings.storeRequestReject),
        ),
      ],
    );
  }
}

/// Snack bars for the one-shot notices; an accepted quote opens its order.
/// Never rebuilds [child].
class _NoticeListener extends StatelessWidget {
  final Widget child;

  const _NoticeListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return BlocListener<StoreRequestCubit, StoreRequestState>(
      listenWhen: (StoreRequestState previous, StoreRequestState current) =>
          current is StoreRequestLoaded &&
          current.notice != null &&
          (previous is! StoreRequestLoaded ||
              previous.notice != current.notice),
      listener: (BuildContext context, StoreRequestState state) {
        final StoreRequestNotice notice = (state as StoreRequestLoaded).notice!;
        switch (notice) {
          case StoreQuoteAccepted(:final int orderId):
            showAppSnackBar(
              context: context,
              message: Strings.storeRequestAcceptedToast,
              type: ToastType.success,
            );
            // Back from tracking returns to where the request was opened.
            context.pushReplacement(AppRoutes.orderTrackingPath(orderId));
          case StoreQuoteRejected():
            showAppSnackBar(
              context: context,
              message: Strings.storeRequestRejectedToast,
              type: ToastType.info,
            );
          case StoreRequestCancelled():
            showAppSnackBar(
              context: context,
              message: Strings.storeRequestCancelledToast,
              type: ToastType.info,
            );
          case final StoreRequestActionRefused refused:
            showAppSnackBar(
              context: context,
              message: refused.message,
              type: ToastType.error,
            );
          case StoreRequestRefreshFailed(:final failure):
            showAppSnackBar(
              context: context,
              message: failure.userMessage,
              type: ToastType.error,
            );
        }
      },
      child: child,
    );
  }
}
