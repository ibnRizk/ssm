import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/order_chat_unread_cubit.dart';

/// The order's way into its chat with the store, with how many messages
/// arrived since it was last open.
class OrderChatEntryCard extends StatelessWidget {
  final int orderId;

  /// What the chat is good for right now, e.g. "Ask the store…".
  final String subtitle;
  final VoidCallback onTap;

  const OrderChatEntryCard({
    super.key,
    required this.orderId,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return DecoratedBox(
      decoration: AppDecorations.card(c),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg.r),
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.md.r),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44.r,
                  height: 44.r,
                  decoration: BoxDecoration(
                    color: c.secondaryLight,
                    borderRadius: BorderRadius.circular(AppRadius.md.r),
                  ),
                  child: Icon(
                    Icons.forum_rounded,
                    size: 24.r,
                    color: c.secondary,
                  ),
                ),
                SizedBox(width: AppSpacing.sm.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        Strings.orderChatTitle,
                        style: AppTextStyles.titleSmall(color: c.textPrimary),
                      ),
                      Text(
                        subtitle,
                        style: AppTextStyles.caption(color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: AppSpacing.xs.w),
                BlocSelector<OrderChatUnreadCubit, OrderChatUnreadState, int>(
                  selector: (OrderChatUnreadState state) => state.of(orderId),
                  builder: (BuildContext context, int unread) => unread == 0
                      ? Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 16.r,
                          color: c.textHint,
                        )
                      : _UnreadBadge(count: unread),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  final int count;

  const _UnreadBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.sm.w,
        vertical: AppSpacing.xxs.h,
      ),
      decoration: BoxDecoration(
        color: context.colors.error,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        Strings.orderChatUnread(count > 99 ? '+99' : count),
        style: AppTextStyles.label(color: Colors.white),
      ),
    );
  }
}
