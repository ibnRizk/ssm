import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/store_item.dart';

/// How much is off: "-20%", or "Save 5 SAR" for a fixed amount. Sits on the
/// product photo's corner.
class OfferBadge extends StatelessWidget {
  final double discount;
  final DiscountType type;

  const OfferBadge({super.key, required this.discount, required this.type});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool percent = type == DiscountType.percent;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.error,
        borderRadius: BorderRadius.circular(AppRadius.sm.r),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 3.h),
        child: Text(
          percent
              ? Strings.offerPercentOff(formatAmount(discount))
              : Strings.offerSaveAmount(formatSar(discount)),
          // Keeps the minus before the number under RTL.
          textDirection: percent ? TextDirection.ltr : null,
          maxLines: 1,
          style: AppTextStyles.label(color: Colors.white),
        ),
      ),
    );
  }
}
