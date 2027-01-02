import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_outlined_button.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../domain/entities/online_payment.dart';
import '../cubit/payment_cubit.dart';
import '../cubit/payment_state.dart';
import '../widgets/payment_web_view.dart';

/// Builds the payment page for a link; swapped in tests, where no web view
/// exists.
typedef PaymentPageBuilder =
    Widget Function(Uri url, VoidCallback onReturned, VoidCallback onLoadFailed);

/// Pays for one thing online: Moyasar's page, then the server's verdict.
/// Open it with `openPayment`, which waits for the [PaymentResult] it pops.
class PaymentScreen extends StatefulWidget {
  final PaymentPageBuilder pageBuilder;

  const PaymentScreen({super.key, this.pageBuilder = _webView});

  static Widget _webView(
    Uri url,
    VoidCallback onReturned,
    VoidCallback onLoadFailed,
  ) => PaymentWebView(
    // A new link is a new page.
    key: ValueKey<Uri>(url),
    url: url,
    onReturned: onReturned,
    onLoadFailed: onLoadFailed,
  );

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back from the bank's app or an SMS code.
    _lifecycle = AppLifecycleListener(
      onShow: () => context.read<PaymentCubit>().checkWhileOpen(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _close() => context.pop(context.read<PaymentCubit>().state.result);

  /// Leaving the open page is confirmed, then the server is asked whether
  /// it was paid; every other state just closes with what it knows.
  Future<void> _onBack() async {
    final PaymentCubit cubit = context.read<PaymentCubit>();
    if (cubit.state is! PaymentOpen) return _close();
    final bool? leave = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(Strings.paymentLeaveTitle),
        content: Text(Strings.paymentLeaveBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(Strings.paymentLeaveStay),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(Strings.paymentLeaveConfirm),
          ),
        ],
      ),
    );
    if (leave ?? false) await cubit.leave();
  }

  @override
  Widget build(BuildContext context) {
    final PaymentCubit cubit = context.read<PaymentCubit>();
    return PopScope<PaymentResult>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: context.colors.background,
        appBar: SimpleAppBar(title: Strings.paymentTitle, onBack: _onBack),
        body: SafeArea(
          child: BlocConsumer<PaymentCubit, PaymentState>(
            listenWhen: (_, PaymentState current) => current is PaymentLeft,
            listener: (_, _) => _close(),
            builder: (BuildContext context, PaymentState state) =>
                switch (state) {
                  PaymentStarting() ||
                  PaymentLeft() => _Waiting(title: Strings.paymentPreparing),
                  PaymentOpen(payment: OnlinePayment(:final Uri? url)) =>
                    // The cubit only opens a payment with a link.
                    url == null
                        ? const SizedBox.shrink()
                        : widget.pageBuilder(
                            url,
                            cubit.onReturned,
                            cubit.checkWhileOpen,
                          ),
                  PaymentVerifying() => _Waiting(
                    title: Strings.paymentVerifying,
                    body: Strings.paymentVerifyingBody,
                  ),
                  PaymentPaid(:final OnlinePayment payment) => _Verdict(
                    icon: Icons.check_circle_rounded,
                    tone: _Tone.success,
                    title: Strings.paymentPaidTitle,
                    body: switch (payment.amount) {
                      final double amount => Strings.paymentPaidBody(
                        '${formatAmount(amount)} '
                        '${currencySymbol(payment.currency)}',
                      ),
                      null => Strings.paymentPaidBodyPlain,
                    },
                    action: (Strings.paymentContinue, _close),
                  ),
                  PaymentFailed() => _failed(cubit),
                  PaymentUnconfirmed() => _Verdict(
                    icon: Icons.hourglass_top_rounded,
                    tone: _Tone.warning,
                    title: Strings.paymentUnconfirmedTitle,
                    body: Strings.paymentUnconfirmedBody,
                    action: (Strings.paymentCheckAgain, cubit.checkAgain),
                    onClose: _close,
                  ),
                  final PaymentStartFailed failed => _startFailed(
                    failed,
                    cubit,
                  ),
                },
          ),
        ),
      ),
    );
  }

  Widget _failed(PaymentCubit cubit) {
    final bool canRetry = cubit.request.subject.canRetryAfterFailure;
    return _Verdict(
      icon: Icons.cancel_rounded,
      tone: _Tone.error,
      title: Strings.paymentFailedTitle,
      body: canRetry
          ? Strings.paymentFailedBody
          : Strings.paymentFailedOrderBody,
      action: canRetry
          ? (Strings.paymentTryAgain, cubit.start)
          : (Strings.paymentClose, _close),
      onClose: canRetry ? _close : null,
    );
  }

  Widget _startFailed(PaymentStartFailed failed, PaymentCubit cubit) =>
      _Verdict(
        icon: Icons.info_rounded,
        tone: _Tone.warning,
        title: failed.isNotPayable
            ? Strings.paymentNotPayableTitle
            : failed.isUnavailable
            ? Strings.paymentUnavailableTitle
            : Strings.paymentStartFailedTitle,
        body: failed.isNotPayable
            ? Strings.paymentNotPayableBody
            : failed.isUnavailable
            ? Strings.paymentUnavailableBody
            : failed.isGatewayError
            ? Strings.paymentGatewayErrorBody
            : failed.failure.userMessage,
        action: failed.canRetry
            ? (Strings.paymentTryAgain, cubit.start)
            : (Strings.paymentClose, _close),
        onClose: failed.canRetry ? _close : null,
      );
}

class _Waiting extends StatelessWidget {
  final String title;
  final String? body;

  const _Waiting({required this.title, this.body});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.screen.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            SizedBox(height: AppSpacing.lg.h),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyles.title(color: c.textPrimary),
            ),
            if (body case final String body) ...<Widget>[
              SizedBox(height: AppSpacing.xs.h),
              Text(
                body,
                textAlign: TextAlign.center,
                style: AppTextStyles.body(color: c.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _Tone { success, warning, error }

/// How it ended, and what the customer can do about it. [onClose] adds a
/// second way out next to [action].
class _Verdict extends StatelessWidget {
  final IconData icon;
  final _Tone tone;
  final String title;
  final String body;
  final (String, VoidCallback) action;
  final VoidCallback? onClose;

  const _Verdict({
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    required this.action,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(AppSpacing.screen.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(
              icon,
              size: 72.r,
              color: switch (tone) {
                _Tone.success => c.success,
                _Tone.warning => c.warning,
                _Tone.error => c.error,
              },
            ),
            SizedBox(height: AppSpacing.lg.h),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyles.h1(color: c.textPrimary),
            ),
            SizedBox(height: AppSpacing.xs.h),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppTextStyles.body(color: c.textSecondary),
            ),
            SizedBox(height: AppSpacing.xxl.h),
            AppButton(btnText: action.$1, onPressed: action.$2),
            if (onClose case final VoidCallback onClose) ...<Widget>[
              SizedBox(height: AppSpacing.sm.h),
              AppOutlinedButton(text: Strings.paymentClose, onPressed: onClose),
            ],
          ],
        ),
      ),
    );
  }
}
