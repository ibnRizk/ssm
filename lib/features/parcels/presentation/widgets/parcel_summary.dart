import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/parcel.dart';
import '../utils/parcel_labels.dart';

/// A parcel's reference and freshness on one row, with its payment and
/// free-delivery chips below.
class ParcelSummary extends StatelessWidget {
  final Parcel parcel;

  const ParcelSummary({super.key, required this.parcel});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final DateTime? updatedAt = parcel.updatedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                Strings.parcelsShipmentReference(parcel.reference),
                style: AppTextStyles.titleSmall(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (updatedAt != null)
              Text(
                parcelUpdatedLabel(
                  updatedAt,
                  DateTime.now(),
                  Localizations.localeOf(context).languageCode,
                ),
                style: AppTextStyles.caption(color: c.textSecondary),
              ),
          ],
        ),
        SizedBox(height: AppSpacing.xs.h),
        Wrap(
          spacing: AppSpacing.xs.w,
          runSpacing: AppSpacing.xxs.h,
          children: <Widget>[
            _Chip(
              label: parcel.statusText,
              background: parcel.status == ParcelStatus.delivered
                  ? c.successLight
                  : parcel.status.isSetback
                  ? c.errorLight
                  : c.secondaryLight,
              foreground: parcel.status == ParcelStatus.delivered
                  ? c.success
                  : parcel.status.isSetback
                  ? c.error
                  : c.secondaryDark,
            ),
            _Chip(
              label: parcel.paymentLabel,
              background: parcel.paymentType == ParcelPaymentType.cod
                  ? c.secondaryLight
                  : c.successLight,
              foreground: parcel.paymentType == ParcelPaymentType.cod
                  ? c.secondaryDark
                  : c.success,
            ),
            if (parcel.deliveryFee == 0)
              _Chip(
                label: Strings.parcelsFreeDelivery,
                background: c.primaryLight,
                foreground: c.primary,
              ),
          ],
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const _Chip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(label, style: AppTextStyles.label(color: foreground)),
    );
  }
}
