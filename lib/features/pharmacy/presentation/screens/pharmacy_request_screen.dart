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
import '../../domain/entities/pharmacy_request_details.dart';
import '../cubit/pharmacy_request_cubit.dart';
import '../cubit/pharmacy_request_state.dart';
import '../utils/pharmacy_request_labels.dart';
import '../widgets/pharmacy_prescription_preview.dart';
import '../widgets/pharmacy_quote_card.dart';

/// One pharmacy request: where it stands, what was asked, the pharmacy's
/// quote, and — while the quote awaits the customer — Accept / Reject.
/// Pushed from "My Orders" or a notification, outside the shell.
class PharmacyRequestScreen extends StatelessWidget {
  const PharmacyRequestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final int id = context.read<PharmacyRequestCubit>().requestId;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(
        title: Strings.pharmacyRequestTitle(id),
        onBack: () => context.pop(),
      ),
      body: SafeArea(
        child: _NoticeListener(
          child: BlocBuilder<PharmacyRequestCubit, PharmacyRequestState>(
            buildWhen:
                (PharmacyRequestState previous, PharmacyRequestState current) =>
                    previous.runtimeType != current.runtimeType ||
                    current is PharmacyRequestError,
            builder: (BuildContext context, PharmacyRequestState state) =>
                switch (state) {
                  PharmacyRequestLoading() => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  PharmacyRequestError(:final failure) => ErrorText(
                    message: failure.userMessage,
                    onRetry: () => context.read<PharmacyRequestCubit>().load(),
                  ),
                  PharmacyRequestLoaded() => const _Content(),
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
      onRefresh: () => context.read<PharmacyRequestCubit>().refresh(),
      child:
          BlocSelector<
            PharmacyRequestCubit,
            PharmacyRequestState,
            PharmacyRequestDetails?
          >(
            selector: (PharmacyRequestState state) =>
                state is PharmacyRequestLoaded ? state.request : null,
            builder: (BuildContext context, PharmacyRequestDetails? request) {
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
                  if (request.medicineAmount != null ||
                      request.total != null) ...<Widget>[
                    SizedBox(height: AppSpacing.lg.h),
                    PharmacyQuoteCard(request: request),
                  ],
                  if (request.awaitsCustomer) ...<Widget>[
                    SizedBox(height: AppSpacing.lg.h),
                    const _QuoteActions(),
                  ],
                ],
              );
            },
          ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final PharmacyRequestDetails request;

  const _StatusBanner({required this.request});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (Color background, Color foreground) = request.status.colors(c);
    final String? reason = request.status == PharmacyRequestStatus.rejected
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
  final PharmacyRequestDetails request;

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
            Strings.pharmacyRequestYourRequest,
            style: AppTextStyles.titleSmall(color: c.textPrimary),
          ),
          if (request.pharmacyName case final String name) ...<Widget>[
            SizedBox(height: AppSpacing.xs.h),
            Row(
              children: <Widget>[
                Icon(
                  Icons.local_pharmacy_rounded,
                  size: 18.r,
                  color: c.success,
                ),
                SizedBox(width: AppSpacing.xxs.w),
                Expanded(
                  child: Text(
                    name,
                    style: AppTextStyles.body(color: c.textSecondary),
                  ),
                ),
              ],
            ),
          ],
          if (request.requestText case final String text) ...<Widget>[
            SizedBox(height: AppSpacing.sm.h),
            Text(text, style: AppTextStyles.body(color: c.textPrimary)),
          ],
          if (request.hasPrescription) ...<Widget>[
            SizedBox(height: AppSpacing.md.h),
            const PharmacyPrescriptionPreview(),
          ],
        ],
      ),
    );
  }
}

/// Accept & order / Reject. Both lock while either answer is on its way.
class _QuoteActions extends StatelessWidget {
  const _QuoteActions();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<
      PharmacyRequestCubit,
      PharmacyRequestState,
      QuoteAnswer
    >(
      selector: (PharmacyRequestState state) =>
          state is PharmacyRequestLoaded ? state.answer : QuoteAnswer.none,
      builder: (BuildContext context, QuoteAnswer answer) {
        final bool busy = answer != QuoteAnswer.none;
        final PharmacyRequestCubit cubit = context.read<PharmacyRequestCubit>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AppButton(
              btnText: Strings.pharmacyRequestAccept,
              isLoading: answer == QuoteAnswer.accepting,
              onPressed: busy ? null : cubit.acceptQuote,
            ),
            SizedBox(height: AppSpacing.sm.h),
            AppOutlinedButton(
              text: answer == QuoteAnswer.rejecting
                  ? Strings.loading
                  : Strings.pharmacyRequestReject,
              textColor: c.error,
              borderColor: c.error,
              onPressed: busy ? null : () => _confirmReject(context, cubit),
            ),
          ],
        );
      },
    );
  }

  static Future<void> _confirmReject(
    BuildContext context,
    PharmacyRequestCubit cubit,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(Strings.pharmacyRequestRejectTitle),
        content: Text(Strings.pharmacyRequestRejectBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(Strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(Strings.pharmacyRequestReject),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.rejectQuote();
  }
}

/// Snack bars for the one-shot notices; an accepted quote opens its order.
/// Never rebuilds [child].
class _NoticeListener extends StatelessWidget {
  final Widget child;

  const _NoticeListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return BlocListener<PharmacyRequestCubit, PharmacyRequestState>(
      listenWhen:
          (PharmacyRequestState previous, PharmacyRequestState current) =>
              current is PharmacyRequestLoaded &&
              current.notice != null &&
              (previous is! PharmacyRequestLoaded ||
                  previous.notice != current.notice),
      listener: (BuildContext context, PharmacyRequestState state) {
        final PharmacyRequestNotice notice =
            (state as PharmacyRequestLoaded).notice!;
        switch (notice) {
          case QuoteAccepted(:final int orderId):
            showAppSnackBar(
              context: context,
              message: Strings.pharmacyRequestAcceptedToast,
              type: ToastType.success,
            );
            // Back from tracking returns to where the request was opened.
            context.pushReplacement(AppRoutes.orderTrackingPath(orderId));
          case QuoteRejected():
            showAppSnackBar(
              context: context,
              message: Strings.pharmacyRequestRejectedToast,
              type: ToastType.info,
            );
          case QuoteAnswerFailed(:final failure, :final bool notActionable):
            showAppSnackBar(
              context: context,
              message: notActionable
                  ? Strings.pharmacyQuoteNotActionable
                  : failure.userMessage,
              type: ToastType.error,
            );
          case RefreshFailed(:final failure):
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
