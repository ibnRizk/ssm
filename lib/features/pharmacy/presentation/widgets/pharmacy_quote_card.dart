import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/pharmacy_request_details.dart';
import '../utils/pharmacy_request_labels.dart';

/// The price a pharmacy gave an older request, from before couriers bought
/// the medicine themselves: medicine, delivery and total. Nothing is added up here
/// beyond what the server leaves out.
class PharmacyQuoteCard extends StatelessWidget {
  final PharmacyRequestDetails request;

  const PharmacyQuoteCard({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double? total = request.total;
    return Container(
      decoration: AppDecorations.card(c),
      padding: EdgeInsets.all(AppSpacing.md.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            Strings.pharmacyRequestQuoteTitle,
            style: AppTextStyles.titleSmall(color: c.textPrimary),
          ),
          if (request.medicineSummary case final String summary) ...<Widget>[
            SizedBox(height: AppSpacing.xs.h),
            Text(summary, style: AppTextStyles.body(color: c.textPrimary)),
          ],
          SizedBox(height: AppSpacing.sm.h),
          if (request.medicineAmount case final double amount)
            _Row(
              label: Strings.pharmacyRequestMedicineLabel,
              value: request.money(amount),
            ),
          if (request.deliveryFee case final double fee) ...<Widget>[
            SizedBox(height: AppSpacing.xs.h),
            _Row(
              label: Strings.orderConfirmationDeliveryFeeLabel,
              value: request.money(fee),
            ),
          ],
          if (total != null) ...<Widget>[
            SizedBox(height: AppSpacing.sm.h),
            Divider(color: c.border, height: 1),
            SizedBox(height: AppSpacing.sm.h),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    Strings.cartTotalLabel,
                    style: AppTextStyles.title(color: c.textPrimary),
                  ),
                ),
                Text(
                  request.money(total),
                  style: AppTextStyles.h2(color: c.secondary),
                ),
              ],
            ),
          ],
          if (request.pharmacyNote case final String note) ...<Widget>[
            SizedBox(height: AppSpacing.md.h),
            Container(
              padding: EdgeInsets.all(AppSpacing.sm.r),
              decoration: BoxDecoration(
                color: c.background,
                borderRadius: BorderRadius.circular(AppRadius.md.r),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.sticky_note_2_outlined,
                    size: 18.r,
                    color: c.textSecondary,
                  ),
                  SizedBox(width: AppSpacing.xs.w),
                  Expanded(
                    child: Text(
                      note,
                      style: AppTextStyles.caption(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;

  const _Row({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(label, style: AppTextStyles.body(color: c.textSecondary)),
        ),
        Text(value, style: AppTextStyles.titleSmall(color: c.textPrimary)),
      ],
    );
  }
}
