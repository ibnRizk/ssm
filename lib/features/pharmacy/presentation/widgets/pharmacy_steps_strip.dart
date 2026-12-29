import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';

/// How a pharmacy request works, at a glance: write it, a courier buys it,
/// receive it and pay.
class PharmacyStepsStrip extends StatelessWidget {
  const PharmacyStepsStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.xs.w,
        vertical: AppSpacing.md.h,
      ),
      decoration: BoxDecoration(
        // Navy in both themes, so the steps read as one banner.
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: <Color>[Palette.primary, Palette.primaryDark],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl.r),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: _Step(
              icon: Icons.edit_note_rounded,
              label: Strings.pharmacyStepWrite,
            ),
          ),
          _Connector(color: c.accent),
          Expanded(
            child: _Step(
              icon: Icons.delivery_dining_rounded,
              label: Strings.pharmacyStepCourier,
            ),
          ),
          _Connector(color: c.accent),
          Expanded(
            child: _Step(
              icon: Icons.payments_rounded,
              label: Strings.pharmacyStepReceive,
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final IconData icon;
  final String label;

  const _Step({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Container(
          width: 44.r,
          height: 44.r,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 24.r, color: context.colors.accent),
        ),
        SizedBox(height: AppSpacing.xs.h),
        Text(
          label,
          textAlign: TextAlign.center,
          style: AppTextStyles.label(color: Colors.white),
        ),
      ],
    );
  }
}

class _Connector extends StatelessWidget {
  final Color color;

  const _Connector({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 20.w,
    height: 2,
    margin: EdgeInsets.only(top: 21.r),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
  );
}
