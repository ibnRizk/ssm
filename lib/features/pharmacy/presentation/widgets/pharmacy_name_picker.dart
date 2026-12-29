import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../catalog/domain/entities/store.dart';

/// Which pharmacy the courier should buy from, if the customer minds: typed
/// into [controller], or [selected] from the list — then shown as a card to
/// remove. [onBrowse] is null when there's no list to pick from.
class PharmacyNamePicker extends StatelessWidget {
  /// Long enough for any pharmacy's name.
  static const int maxNameLength = 100;

  final TextEditingController controller;
  final Store? selected;
  final VoidCallback? onBrowse;
  final VoidCallback onClear;

  const PharmacyNamePicker({
    super.key,
    required this.controller,
    required this.selected,
    required this.onBrowse,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final Store? store = selected;
    if (store != null) return _Selected(store: store, onClear: onClear);
    final AppColors c = context.colors;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg.r),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      controller: controller,
      maxLength: maxNameLength,
      textInputAction: TextInputAction.done,
      style: AppTextStyles.body(color: c.textPrimary),
      decoration: InputDecoration(
        filled: true,
        fillColor: c.surface,
        counterText: '',
        contentPadding: EdgeInsets.all(AppSpacing.md.r),
        hintText: Strings.pharmacyNameHint,
        hintStyle: AppTextStyles.body(color: c.textHint),
        helperText: Strings.pharmacyNameHelper,
        helperStyle: AppTextStyles.caption(color: c.textSecondary),
        helperMaxLines: 2,
        suffixIcon: onBrowse == null
            ? null
            : Padding(
                padding: EdgeInsetsDirectional.only(end: AppSpacing.xxs.w),
                child: TextButton(
                  onPressed: onBrowse,
                  child: Text(
                    Strings.pharmacyFromList,
                    style: AppTextStyles.label(color: c.secondaryDark),
                  ),
                ),
              ),
        border: border(c.border),
        enabledBorder: border(c.border),
        focusedBorder: border(c.primary, 2),
      ),
    );
  }
}

class _Selected extends StatelessWidget {
  final Store store;
  final VoidCallback onClear;

  const _Selected({required this.store, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final String? address = store.address;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.sm.w,
        AppSpacing.sm.h,
        AppSpacing.xxs.w,
        AppSpacing.sm.h,
      ),
      decoration: AppDecorations.card(c),
      child: Row(
        children: <Widget>[
          Container(
            width: 44.r,
            height: 44.r,
            decoration: BoxDecoration(
              color: c.successLight,
              borderRadius: BorderRadius.circular(AppRadius.md.r),
            ),
            child: Icon(
              Icons.local_pharmacy_rounded,
              size: 24.r,
              color: c.success,
            ),
          ),
          SizedBox(width: AppSpacing.sm.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  store.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleSmall(color: c.textPrimary),
                ),
                if (address != null)
                  Text(
                    address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption(color: c.textSecondary),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClear,
            tooltip: Strings.pharmacyClearChoice,
            icon: Icon(Icons.close_rounded, size: 20.r, color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}
