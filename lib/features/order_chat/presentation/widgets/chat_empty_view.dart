import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';

/// No messages yet. While the chat is open, a few openers to start from;
/// tapping one hands it to [onStarter] to edit or send.
class ChatEmptyView extends StatelessWidget {
  final bool canSend;
  final ValueChanged<String> onStarter;

  const ChatEmptyView({
    super.key,
    required this.canSend,
    required this.onStarter,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(AppSpacing.xl.r),
        child: Column(
          children: <Widget>[
            Container(
              width: 88.r,
              height: 88.r,
              decoration: BoxDecoration(
                color: c.secondaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.forum_rounded, size: 40.r, color: c.secondary),
            ),
            SizedBox(height: AppSpacing.md.h),
            if (!canSend)
              Text(
                Strings.orderChatEmptyClosed,
                textAlign: TextAlign.center,
                style: AppTextStyles.body(color: c.textSecondary),
              )
            else ...<Widget>[
              Text(
                Strings.orderChatEmptyTitle,
                style: AppTextStyles.h2(color: c.textPrimary),
              ),
              SizedBox(height: AppSpacing.xxs.h),
              Text(
                Strings.orderChatEmptyBody,
                textAlign: TextAlign.center,
                style: AppTextStyles.body(color: c.textSecondary),
              ),
              SizedBox(height: AppSpacing.lg.h),
              for (final String starter in <String>[
                Strings.orderChatStarterReady,
                Strings.orderChatStarterChange,
                Strings.orderChatStarterMissing,
              ])
                Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.xs.h),
                  child: OutlinedButton(
                    onPressed: () => onStarter(starter),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: c.surface,
                      side: BorderSide(color: c.border),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      starter,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body(color: c.textPrimary),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
