import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/activity_item.dart';
import '../utils/activity_labels.dart';

/// One "My Orders" card — a store order, a pharmacy request or a parcel:
/// a type icon, the title and when/which, the status pill, then the type
/// badge, items and amount. The whole card opens its details; a past store
/// order also offers Reorder.
class ActivityCard extends StatelessWidget {
  final ActivityItem item;

  /// Null when the item can't be opened (no usable id).
  final VoidCallback? onTap;

  /// Shown only when set.
  final VoidCallback? onReorder;
  final bool reordering;

  const ActivityCard({
    super.key,
    required this.item,
    this.onTap,
    this.onReorder,
    this.reordering = false,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (Color iconBackground, Color iconColor) = item.iconColors(c);
    final (Color pillBackground, Color pillColor) = item.toneColors(c);
    final String status = item.statusText;
    final String? items = item.itemsText;
    final String? amount = item.amountText;
    final String meta = item.metaLine(
      DateTime.now(),
      Localizations.localeOf(context).languageCode,
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
        child: Ink(
          decoration: AppDecorations.card(c),
          padding: EdgeInsets.all(AppSpacing.md.r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 44.r,
                    height: 44.r,
                    decoration: BoxDecoration(
                      color: iconBackground,
                      borderRadius: BorderRadius.circular(AppRadius.md.r),
                    ),
                    child: Icon(item.icon, color: iconColor, size: 22.r),
                  ),
                  SizedBox(width: AppSpacing.sm.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.titleText,
                          style: AppTextStyles.titleSmall(color: c.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (meta.isNotEmpty) ...<Widget>[
                          SizedBox(height: 2.h),
                          Text(
                            meta,
                            style: AppTextStyles.caption(
                              color: c.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (status.isNotEmpty) ...<Widget>[
                    SizedBox(width: AppSpacing.xs.w),
                    _Pill(
                      text: status,
                      background: pillBackground,
                      foreground: pillColor,
                    ),
                  ],
                ],
              ),
              SizedBox(height: AppSpacing.sm.h),
              Row(
                children: <Widget>[
                  _Pill(
                    text: item.kind.label,
                    background: c.background,
                    foreground: c.textSecondary,
                  ),
                  if (items != null) ...<Widget>[
                    SizedBox(width: AppSpacing.xs.w),
                    Expanded(
                      child: Text(
                        items,
                        style: AppTextStyles.caption(color: c.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (amount != null) ...<Widget>[
                    SizedBox(width: AppSpacing.sm.w),
                    Text(
                      amount,
                      style: AppTextStyles.titleSmall(color: c.textPrimary),
                    ),
                  ],
                ],
              ),
              if (onReorder != null) ...<Widget>[
                SizedBox(height: AppSpacing.sm.h),
                _ReorderButton(reordering: reordering, onTap: onReorder!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;

  const _Pill({
    required this.text,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(text, style: AppTextStyles.label(color: foreground)),
    );
  }
}

/// A soft tinted secondary button — Reorder is the card's second action.
class _ReorderButton extends StatelessWidget {
  final bool reordering;
  final VoidCallback onTap;

  const _ReorderButton({required this.reordering, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return GestureDetector(
      onTap: reordering ? null : onTap,
      child: Container(
        height: 40.h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.secondaryLight,
          borderRadius: BorderRadius.circular(AppRadius.md.r),
        ),
        child: reordering
            ? SizedBox.square(
                dimension: 18.r,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: c.secondary,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.replay_rounded, size: 18.r, color: c.secondary),
                  SizedBox(width: AppSpacing.xxs.w),
                  Text(
                    Strings.ordersReorderButton,
                    style: AppTextStyles.button(color: c.secondary),
                  ),
                ],
              ),
      ),
    );
  }
}
