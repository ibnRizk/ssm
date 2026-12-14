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

/// One row of "My requests": the store, the request's number and date,
/// its status, and the total once the store priced it.
class StoreRequestCard extends StatelessWidget {
  final StoreRequestDetails request;
  final VoidCallback onTap;

  const StoreRequestCard({
    super.key,
    required this.request,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (Color pillBackground, Color pillForeground) = request.status.colors(
      c,
    );
    final double? total = request.total;
    final DateTime? createdAt = request.createdAt;
    final String reference = Strings.storeRequestDetailsTitle('${request.id}');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
        onTap: onTap,
        child: Container(
          decoration: AppDecorations.card(c),
          padding: EdgeInsets.all(AppSpacing.md.r),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 40.r,
                height: 40.r,
                decoration: BoxDecoration(
                  color: c.warningLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shopping_basket_rounded,
                  color: c.warning,
                  size: 22.r,
                ),
              ),
              SizedBox(width: AppSpacing.sm.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      request.storeName ?? reference,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleSmall(color: c.textPrimary),
                    ),
                    SizedBox(height: AppSpacing.xxs.h),
                    Text(
                      <String>[
                        if (request.storeName != null) reference,
                        if (createdAt != null)
                          DateFormat.yMMMd(
                            Localizations.localeOf(context).toString(),
                          ).format(createdAt),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption(color: c.textSecondary),
                    ),
                    if (request.requestText case final String text) ...<Widget>[
                      SizedBox(height: AppSpacing.xxs.h),
                      Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption(color: c.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: AppSpacing.sm.w),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm.w,
                      vertical: AppSpacing.xxs.h,
                    ),
                    decoration: BoxDecoration(
                      color: pillBackground,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      request.statusText,
                      style: AppTextStyles.label(color: pillForeground),
                    ),
                  ),
                  if (total != null) ...<Widget>[
                    SizedBox(height: AppSpacing.xs.h),
                    Text(
                      request.money(total),
                      style: AppTextStyles.titleSmall(color: c.secondary),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
