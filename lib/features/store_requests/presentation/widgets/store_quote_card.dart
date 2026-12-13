import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/store_request_details.dart';
import '../utils/store_request_labels.dart';

/// The store's quote — what it will deliver, the items, the delivery fee
/// and the total the order is created with. Nothing is added up here
/// beyond what the server leaves out.
class StoreQuoteCard extends StatelessWidget {
  final StoreRequestDetails request;

  const StoreQuoteCard({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double? total = request.total;
    final DateTime? expiresAt = request.quoteExpiresAt;
    return Container(
      decoration: AppDecorations.card(c),
      padding: EdgeInsets.all(AppSpacing.md.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            Strings.storeRequestQuoteTitle,
            style: AppTextStyles.titleSmall(color: c.textPrimary),
          ),
          if (request.quoteSummary case final String summary) ...<Widget>[
            SizedBox(height: AppSpacing.xs.h),
            Text(summary, style: AppTextStyles.body(color: c.textPrimary)),
          ],
          SizedBox(height: AppSpacing.sm.h),
          if (request.itemsAmount case final double amount)
            _Row(
              label: Strings.storeRequestItemsLabel,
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
          if (request.awaitsCustomer && expiresAt != null) ...<Widget>[
            SizedBox(height: AppSpacing.xs.h),
            Text(
              Strings.storeRequestExpires(
                DateFormat.MMMd(
                  Localizations.localeOf(context).toString(),
                ).add_jm().format(expiresAt),
              ),
              style: AppTextStyles.caption(color: c.warning),
            ),
          ],
          if (request.merchantNote case final String note) ...<Widget>[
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
