import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../cart/presentation/cubit/cart_cubit.dart';
import '../../../cart/presentation/cubit/cart_state.dart';
import '../../../catalog/domain/entities/store_item.dart';
import '../../../catalog/presentation/widgets/offer_badge.dart';
import '../../../catalog/presentation/widgets/offer_countdown.dart';

/// A single menu item: photo, name/description/price, and the orange "add
/// to cart" button. While something is off, the photo carries the discount
/// badge, the old price is struck through, and an offer with an end date
/// counts down to it. The running total shows up in the floating cart bar.
///
/// Stateful only to fall back to the full price the moment an offer ends.
class RestaurantProductCard extends StatefulWidget {
  final StoreItem item;

  /// The store whose menu this is — the item itself may not say, and the
  /// cart needs it to keep to one store.
  final int storeId;

  const RestaurantProductCard({
    super.key,
    required this.item,
    required this.storeId,
  });

  @override
  State<RestaurantProductCard> createState() => _RestaurantProductCardState();
}

class _RestaurantProductCardState extends State<RestaurantProductCard> {
  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final StoreItem item = widget.item;
    final String? description = item.description;
    final DateTime now = DateTime.now();
    final double? before = item.priceBeforeAt(now);
    final DateTime? endsAt = before == null ? null : item.offer?.endsAt;
    return Container(
      width: double.infinity,
      decoration: AppDecorations.card(c),
      // Drawn over the card, so it doesn't move the content.
      foregroundDecoration: before == null
          ? null
          : BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg.r),
              border: Border.all(color: c.secondary.withValues(alpha: 0.45)),
            ),
      padding: EdgeInsets.all(AppSpacing.sm.r),
      child: Row(
        children: <Widget>[
          _Photo(item: item, discounted: before != null),
          SizedBox(width: AppSpacing.sm.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.name,
                  style: AppTextStyles.titleSmall(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (description != null) ...<Widget>[
                  SizedBox(height: 2.h),
                  Text(
                    description,
                    style: AppTextStyles.caption(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                SizedBox(height: AppSpacing.xs.h),
                _Price(price: item.priceAt(now), before: before),
                if (endsAt != null) ...<Widget>[
                  SizedBox(height: AppSpacing.xs.h),
                  OfferCountdown(
                    endsAt: endsAt,
                    onEnded: () => setState(() {}),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: AppSpacing.xs.w),
          _AddButton(item: item, storeId: widget.storeId),
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  final StoreItem item;
  final bool discounted;

  const _Photo({required this.item, required this.discounted});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double discount = item.offer?.discount ?? item.discount;
    return Stack(
      children: <Widget>[
        AppNetworkImage(
          url: item.imageUrl,
          width: 84.r,
          height: 84.r,
          borderRadius: BorderRadius.circular(AppRadius.md.r),
          fallback: ColoredBox(
            color: c.secondaryLight,
            child: Icon(
              Icons.fastfood_outlined,
              color: c.secondary,
              size: 32.r,
            ),
          ),
        ),
        if (discounted && discount > 0)
          PositionedDirectional(
            top: 4.r,
            start: 4.r,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 76.r),
              child: FittedBox(
                child: OfferBadge(
                  discount: discount,
                  type: item.offer?.discountType ?? item.discountType,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What it costs now, and — when that's less — what it cost [before].
class _Price extends StatelessWidget {
  final double price;
  final double? before;

  const _Price({required this.price, required this.before});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double? before = this.before;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.xs.w,
      children: <Widget>[
        Text(
          formatSar(price),
          style: before == null
              ? AppTextStyles.titleSmall(color: c.textPrimary)
              : AppTextStyles.title(color: c.secondaryDark),
        ),
        if (before != null)
          Text(
            formatSar(before),
            semanticsLabel: Strings.offerPriceBefore(formatSar(before)),
            style: AppTextStyles.caption(color: c.textHint).copyWith(
              decoration: TextDecoration.lineThrough,
              decorationColor: c.textHint,
            ),
          ),
      ],
    );
  }
}

/// Rebuilds alone when this item starts or stops being added.
class _AddButton extends StatelessWidget {
  final StoreItem item;
  final int storeId;

  const _AddButton({required this.item, required this.storeId});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<CartCubit, CartState, bool>(
      selector: (CartState state) =>
          state is CartLoaded && state.addingItemIds.contains(item.id),
      builder: (BuildContext context, bool adding) => GestureDetector(
        onTap: adding
            ? null
            : () => context.read<CartCubit>().addItem(
                CartItemRequest(
                  itemId: item.id,
                  storeId: item.storeId ?? storeId,
                  unitPrice: item.priceAt(DateTime.now()),
                ),
              ),
        child: Container(
          width: 32.r,
          height: 32.r,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.secondary),
          child: adding
              ? Padding(
                  padding: EdgeInsets.all(8.r),
                  child: const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.add, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}
