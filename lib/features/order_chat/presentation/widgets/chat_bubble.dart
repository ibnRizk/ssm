import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/media/widgets/full_screen_photo.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/order_chat_cubit.dart';
import '../utils/chat_entries.dart';
import '../utils/order_chat_labels.dart';
import 'chat_photo.dart';

/// One message: the customer's in navy on their side, the store's on a card
/// on the other. Under a message that didn't get through: retry or delete.
class ChatBubble extends StatelessWidget {
  final ChatEntry entry;

  /// The photo on this device, when it was sent from this screen.
  final String? localPhoto;

  /// The chat is open, so a failed message can be sent again.
  final bool canRetry;

  const ChatBubble({
    super.key,
    required this.entry,
    this.localPhoto,
    this.canRetry = true,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final ChatEntry entry = this.entry;
    final bool mine = entry.isMine;
    final Color foreground = mine ? Colors.white : c.textPrimary;
    final Radius round = Radius.circular(18.r);
    final Radius tail = entry.endsRun ? Radius.circular(4.r) : round;

    final (String? body, Widget? photo) = switch (entry) {
      StoredEntry(:final message) => (
        message.body,
        message.hasImage
            ? localPhoto == null
                  ? RemoteChatPhoto(messageId: message.id)
                  : _LocalPhoto(path: localPhoto!)
            : null,
      ),
      OutgoingEntry(:final message) => (
        message.body,
        message.photo == null ? null : _LocalPhoto(path: message.photo!.path),
      ),
    };
    final bool failed = entry is OutgoingEntry && entry.message.failed;

    final Widget bubble = Container(
      // A photo's caption wraps to the photo's width.
      constraints: BoxConstraints(
        maxWidth: photo == null ? 280.w : ChatPhotoFrame.side + 10.r,
      ),
      padding: EdgeInsets.all(4.r),
      decoration: BoxDecoration(
        // Navy in both themes, like the app's other banners.
        color: mine ? Palette.primary : c.surface,
        border: mine ? null : Border.all(color: c.border),
        borderRadius: BorderRadiusDirectional.only(
          topStart: round,
          topEnd: round,
          bottomStart: mine ? round : tail,
          bottomEnd: mine ? tail : round,
        ),
      ),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ?photo,
            if (body != null)
              Padding(
                padding: EdgeInsets.fromLTRB(10.w, 6.h, 10.w, 0),
                child: Text(body, style: AppTextStyles.body(color: foreground)),
              ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: EdgeInsets.fromLTRB(10.w, 2.h, 10.w, 4.h),
                child: _Meta(
                  entry: entry,
                  color: mine
                      ? Colors.white.withValues(alpha: 0.7)
                      : c.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: entry.endsRun ? AppSpacing.sm.h : 3.h),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: <Widget>[
          bubble,
          if (failed)
            _FailedActions(localId: entry.message.localId, canRetry: canRetry),
        ],
      ),
    );
  }
}

/// When it was sent, and for the customer's own: on its way, sent, or read.
class _Meta extends StatelessWidget {
  final ChatEntry entry;
  final Color color;

  const _Meta({required this.entry, required this.color});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final DateTime? time = entry.time;
    final (IconData, Color, String)? mark = switch (entry) {
      OutgoingEntry(:final message) =>
        message.failed
            ? (Icons.error_outline_rounded, c.accent, Strings.orderChatNotSent)
            : (Icons.schedule_rounded, color, Strings.orderChatSending),
      StoredEntry(:final message) when message.isMine =>
        message.readAt == null
            ? (Icons.done_rounded, color, Strings.orderChatSent)
            : (Icons.done_all_rounded, c.accent, Strings.orderChatRead),
      StoredEntry() => null,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (time != null)
          Text(
            chatTimeLabel(
              time,
              languageCode: Localizations.localeOf(context).languageCode,
            ),
            style: AppTextStyles.label(color: color),
          ),
        if (mark case (final IconData icon, final Color tint, final String l))
          Padding(
            padding: EdgeInsetsDirectional.only(start: 4.w),
            child: Icon(icon, size: 14.r, color: tint, semanticLabel: l),
          ),
      ],
    );
  }
}

class _FailedActions extends StatelessWidget {
  final int localId;
  final bool canRetry;

  const _FailedActions({required this.localId, required this.canRetry});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final OrderChatCubit cubit = context.read<OrderChatCubit>();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          Strings.orderChatNotSent,
          style: AppTextStyles.caption(color: c.error),
        ),
        SizedBox(width: AppSpacing.xs.w),
        if (canRetry)
          TextButton(
            onPressed: () => cubit.retry(localId),
            child: Text(
              Strings.retry,
              style: AppTextStyles.label(color: c.textPrimary),
            ),
          ),
        TextButton(
          onPressed: () => cubit.discard(localId),
          child: Text(
            Strings.orderChatDelete,
            style: AppTextStyles.label(color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _LocalPhoto extends StatelessWidget {
  final String path;

  const _LocalPhoto({required this.path});

  @override
  Widget build(BuildContext context) {
    final FileImage image = FileImage(File(path));
    return ChatPhotoFrame(
      image: image,
      onTap: () => showFullScreenPhoto(context, image),
    );
  }
}
