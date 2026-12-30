import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/session/ensure_signed_in.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../catalog/domain/entities/catalog_category.dart';
import '../cubit/home_cubit.dart';
import '../cubit/home_state.dart';
import '../utils/category_icon.dart';

/// The zone's categories, in a 3-column grid. Pharmacy is one of them
/// (from `GET /categories`) — no fixed card of its own any more; the admin
/// can hide it from the list without breaking its stores.
class HomeCategoriesSection extends StatelessWidget {
  const HomeCategoriesSection({super.key});

  /// Three rows of three.
  static const int _maxCategories = 9;
  static const int _columns = 3;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                Strings.homeCategoriesTitle,
                style: AppTextStyles.h2(color: c.textPrimary),
              ),
            ),
            GestureDetector(
              onTap: () => context.push(AppRoutes.restaurants),
              child: Text(
                Strings.homeViewAll,
                style: AppTextStyles.titleSmall(color: c.secondary),
              ),
            ),
          ],
        ),
        SizedBox(height: AppSpacing.md.h),
        BlocSelector<HomeCubit, HomeState, List<CatalogCategory>>(
          selector: (HomeState state) => state is HomeLoaded
              ? state.categories
              : const <CatalogCategory>[],
          builder: (BuildContext context, List<CatalogCategory> categories) {
            final String languageCode = Localizations.localeOf(
              context,
            ).languageCode;
            // `Wrap` with an explicit item width, so a short last row is
            // centered as a group instead of stretched or pushed to a side
            // (which looks unbalanced under RTL).
            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double gap = AppSpacing.sm.w;
                final double itemWidth =
                    (constraints.maxWidth - gap * (_columns - 1)) / _columns;
                return Wrap(
                  alignment: WrapAlignment.center,
                  spacing: gap,
                  runSpacing: AppSpacing.sm.h,
                  children: <Widget>[
                    for (final CatalogCategory category in categories.take(
                      _maxCategories,
                    ))
                      SizedBox(
                        width: itemWidth,
                        child: _CategoryCard(
                          label: category.nameFor(languageCode),
                          imageUrl: category.imageUrl,
                          icon: categoryIcon(category),
                          onTap: () => _openCategory(context, category),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }

  /// Pharmacy opens its request form (a request needs the customer's
  /// token, so a guest signs in first). Any other category lists its
  /// stores; each store then opens a request or its catalog by its own
  /// `ordering_mode` (see `openStore`).
  Future<void> _openCategory(
    BuildContext context,
    CatalogCategory category,
  ) async {
    if (!category.isPharmacy) {
      context.push(AppRoutes.categoryStoresPath(category.id), extra: category);
      return;
    }
    if (!await ensureSignedIn(context) || !context.mounted) return;
    context.push(AppRoutes.pharmacyOrder);
  }
}

class _CategoryCard extends StatelessWidget {
  final String label;
  final String? imageUrl;

  /// Shown when there's no [imageUrl] or it fails to load.
  final IconData icon;
  final VoidCallback onTap;

  const _CategoryCard({
    required this.label,
    required this.icon,
    required this.onTap,
    this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.md.h),
        decoration: AppDecorations.card(c),
        child: Column(
          children: <Widget>[
            AppNetworkImage(
              url: imageUrl,
              width: 40.r,
              height: 40.r,
              borderRadius: BorderRadius.circular(20.r),
              fallback: ColoredBox(
                color: c.primaryLight,
                child: Icon(icon, color: c.primary, size: 20.r),
              ),
            ),
            SizedBox(height: AppSpacing.xs.h),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.xxs.w),
              child: Text(
                label,
                style: AppTextStyles.caption(color: c.textPrimary),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
