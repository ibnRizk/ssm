import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_button.dart';

/// "Awaiting payment — Pay now": an order or parcel chosen to be paid
/// online that isn't yet. What lets a customer who left the payment page,
/// or whose app was closed on it, finish later.
class AwaitingPaymentCard extends StatelessWidget {
  final String message;
  final VoidCallback onPay;

  const AwaitingPaymentCard({
    super.key,
    required this.message,
    required this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      padding: EdgeInsets.all(AppSpacing.md.r),
      decoration: BoxDecoration(
        color: c.warningLight,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            Strings.paymentAwaitingTitle,
            style: AppTextStyles.titleSmall(color: c.textPrimary),
          ),
          SizedBox(height: AppSpacing.xxs.h),
          Text(message, style: AppTextStyles.body(color: c.textPrimary)),
          SizedBox(height: AppSpacing.sm.h),
          AppButton(btnText: Strings.paymentPayNow, onPressed: onPay),
        ],
      ),
    );
  }
}
