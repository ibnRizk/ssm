import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

/// One bordered choice in a short, always-visible list — how to pay, at
/// checkout and when sending a parcel.
class RadioOptionTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  const RadioOptionTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md.r),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(AppSpacing.sm.r),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md.r),
            border: Border.all(
              color: selected ? c.secondary : c.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? c.secondary : c.textHint,
                size: 20.r,
              ),
              SizedBox(width: AppSpacing.sm.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: AppTextStyles.body(color: c.textPrimary)),
                    if (subtitle case final String subtitle)
                      Text(
                        subtitle,
                        style: AppTextStyles.caption(color: c.textSecondary),
                      ),
                  ],
                ),
              ),
              if (icon case final IconData icon)
                Icon(icon, color: c.textSecondary, size: 20.r),
            ],
          ),
        ),
      ),
    );
  }
}
