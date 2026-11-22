import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/orders_state.dart';

/// "Current | Past" — a two-segment switch.
class OrdersSectionSwitch extends StatelessWidget {
  final OrdersSection selected;
  final ValueChanged<OrdersSection> onSelected;

  const OrdersSectionSwitch({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  static String _label(OrdersSection section) => switch (section) {
    OrdersSection.running => Strings.ordersFilterCurrent,
    OrdersSection.past => Strings.ordersFilterPast,
  };

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      height: 44.h,
      padding: EdgeInsets.all(4.r),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: <Widget>[
          for (final OrdersSection section in OrdersSection.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: section == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelected(section),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: section == selected
                          ? c.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      _label(section),
                      style: section == selected
                          ? AppTextStyles.titleSmall(color: Colors.white)
                          : AppTextStyles.body(color: c.textSecondary),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// All / Stores / Pharmacy / Parcels — filters what's loaded.
class ActivityTypeChips extends StatelessWidget {
  final ActivityTypeFilter selected;
  final ValueChanged<ActivityTypeFilter> onSelected;

  const ActivityTypeChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  static String _label(ActivityTypeFilter type) => switch (type) {
    ActivityTypeFilter.all => Strings.ordersFilterAll,
    ActivityTypeFilter.stores => Strings.ordersTypeStores,
    ActivityTypeFilter.pharmacy => Strings.ordersTypePharmacy,
    ActivityTypeFilter.parcels => Strings.ordersTypeParcels,
  };

  static IconData _icon(ActivityTypeFilter type) => switch (type) {
    ActivityTypeFilter.all => Icons.apps_rounded,
    ActivityTypeFilter.stores => Icons.storefront_rounded,
    ActivityTypeFilter.pharmacy => Icons.medication_rounded,
    ActivityTypeFilter.parcels => Icons.inventory_2_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final ActivityTypeFilter type in ActivityTypeFilter.values)
            Padding(
              padding: EdgeInsetsDirectional.only(end: AppSpacing.xs.w),
              child: ChoiceChip(
                selected: type == selected,
                onSelected: (_) => onSelected(type),
                showCheckmark: false,
                avatar: Icon(
                  _icon(type),
                  size: 16.r,
                  color: type == selected ? Colors.white : c.textSecondary,
                ),
                label: Text(_label(type)),
                labelStyle: AppTextStyles.label(
                  color: type == selected ? Colors.white : c.textPrimary,
                ),
                selectedColor: c.secondary,
                backgroundColor: c.surface,
                side: BorderSide(
                  color: type == selected ? c.secondary : c.border,
                ),
                shape: const StadiumBorder(),
              ),
            ),
        ],
      ),
    );
  }
}
