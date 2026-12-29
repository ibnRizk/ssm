import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../theme/app_colors.dart';
import '../theme/app_decorations.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/money_format.dart';
import '../utils/values/strings.dart';

/// What a pharmacy order costs: the app's amount is the delivery alone; the
/// courier buys the medicine and is paid back per the pharmacy's invoice.
/// Shown on the request form, the sent request and the order's tracking.
class CourierPurchaseCard extends StatelessWidget {
  /// Null before the request is sent — the server works it out from the
  /// location.
  final double? deliveryFee;

  const CourierPurchaseCard({super.key, this.deliveryFee});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double? fee = deliveryFee;
    return Container(
      width: double.infinity,
      decoration: AppDecorations.card(c),
      padding: EdgeInsets.all(AppSpacing.md.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            Strings.courierPurchaseTitle,
            style: AppTextStyles.title(color: c.textPrimary),
          ),
          SizedBox(height: AppSpacing.sm.h),
          _Row(
            icon: Icons.delivery_dining_rounded,
            label: Strings.orderConfirmationDeliveryFeeLabel,
            value: fee == null
                ? Strings.courierPurchaseFeeUnknown
                : formatSar(fee),
            emphasized: fee != null,
          ),
          SizedBox(height: AppSpacing.sm.h),
          _Row(
            icon: Icons.receipt_long_rounded,
            label: Strings.courierPurchaseMedicineLabel,
            value: Strings.courierPurchaseMedicineValue,
          ),
          SizedBox(height: AppSpacing.md.h),
          Container(
            padding: EdgeInsets.all(AppSpacing.sm.r),
            decoration: BoxDecoration(
              color: c.secondaryLight,
              borderRadius: BorderRadius.circular(AppRadius.md.r),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.info_outline_rounded,
                  size: 18.r,
                  color: c.secondary,
                ),
                SizedBox(width: AppSpacing.xs.w),
                Expanded(
                  child: Text(
                    Strings.courierPurchaseNote,
                    style: AppTextStyles.caption(color: c.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool emphasized;

  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Row(
      children: <Widget>[
        Container(
          width: 32.r,
          height: 32.r,
          decoration: BoxDecoration(
            color: c.background,
            borderRadius: BorderRadius.circular(AppRadius.sm.r),
          ),
          child: Icon(icon, size: 18.r, color: c.textSecondary),
        ),
        SizedBox(width: AppSpacing.sm.w),
        Text(label, style: AppTextStyles.body(color: c.textSecondary)),
        SizedBox(width: AppSpacing.sm.w),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: emphasized
                ? AppTextStyles.title(color: c.secondaryDark)
                : AppTextStyles.titleSmall(color: c.textPrimary),
          ),
        ),
      ],
    );
  }
}
