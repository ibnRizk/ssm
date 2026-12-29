import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';

/// One titled part of the pharmacy form, tagged when it can be skipped.
class PharmacySection extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool optional;
  final Widget child;

  const PharmacySection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.optional = false,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, size: 20.r, color: c.secondary),
            SizedBox(width: AppSpacing.xs.w),
            Expanded(
              child: Text(
                title,
                style: AppTextStyles.title(color: c.textPrimary),
              ),
            ),
            if (optional)
              Text(
                Strings.optionalTag,
                style: AppTextStyles.caption(color: c.textSecondary),
              ),
          ],
        ),
        SizedBox(height: AppSpacing.sm.h),
        child,
      ],
    );
  }
}
