import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/media/picked_photo.dart';
import '../../../../core/media/widgets/photo_source_sheet.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/extension.dart';
import '../../../../core/utils/values/strings.dart';
import '../../domain/entities/order_message.dart';
import '../cubit/order_chat_cubit.dart';
import '../cubit/order_chat_state.dart';

/// Where the customer writes: attach, type, send. While the chat is closed,
/// a note saying so takes its place. The screen owns [controller].
class ChatComposer extends StatelessWidget {
  final TextEditingController controller;

  const ChatComposer({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        boxShadow: AppShadows.bottomBar,
      ),
      child: SafeArea(
        top: false,
        child: BlocSelector<OrderChatCubit, OrderChatState, bool>(
          selector: (OrderChatState state) =>
              state is OrderChatLoaded && state.canSend,
          builder: (BuildContext context, bool canSend) =>
              canSend ? _Input(controller: controller) : const _ClosedNote(),
        ),
      ),
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController controller;

  const _Input({required this.controller});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<OrderChatCubit, OrderChatState, (PickedPhoto?, bool)>(
      selector: (OrderChatState state) => state is OrderChatLoaded
          ? (state.attachment, state.picking)
          : (null, false),
      builder: (BuildContext context, (PickedPhoto?, bool) slice) {
        final (PickedPhoto? photo, bool picking) = slice;
        return Padding(
          padding: EdgeInsets.all(AppSpacing.xs.r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (photo != null) _AttachedPhoto(photo: photo),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  IconButton(
                    onPressed: picking ? null : () => _attach(context),
                    tooltip: Strings.orderChatAttach,
                    icon: Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 24.r,
                      color: picking ? c.textHint : c.textSecondary,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: OrderMessage.maxBodyLength,
                      textCapitalization: TextCapitalization.sentences,
                      style: AppTextStyles.body(color: c.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        counterText: '',
                        filled: true,
                        fillColor: c.background,
                        hintText: Strings.orderChatInputHint,
                        hintStyle: AppTextStyles.body(color: c.textHint),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.md.w,
                          vertical: AppSpacing.sm.h,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.xxl.r),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: AppSpacing.xs.w),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (BuildContext context, TextEditingValue value, _) {
                      final bool ready =
                          photo != null || value.text.trim().isNotEmpty;
                      return IconButton.filled(
                        onPressed: ready ? () => _send(context) : null,
                        tooltip: Strings.orderChatSend,
                        style: IconButton.styleFrom(
                          backgroundColor: c.secondary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: c.border,
                          disabledForegroundColor: c.textHint,
                        ),
                        // Mirrored by the icon itself under RTL.
                        icon: Icon(Icons.send_rounded, size: 22.r),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _send(BuildContext context) {
    if (context.read<OrderChatCubit>().send(controller.text)) {
      controller.clear();
    }
  }

  Future<void> _attach(BuildContext context) async {
    final OrderChatCubit cubit = context.read<OrderChatCubit>();
    final PhotoSource? source = await showPhotoSourceSheet(context);
    if (source != null) await cubit.pickPhoto(source);
  }
}

class _AttachedPhoto extends StatelessWidget {
  final PickedPhoto photo;

  const _AttachedPhoto({required this.photo});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double side = 72.r;
    return Padding(
      padding: EdgeInsets.all(AppSpacing.xs.r),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md.r),
            child: Image.file(
              File(photo.path),
              width: side,
              height: side,
              fit: BoxFit.cover,
              cacheWidth: side.cacheSize(context),
              errorBuilder: (_, _, _) => Container(
                width: side,
                height: side,
                color: c.background,
                child: Icon(Icons.image_outlined, color: c.textHint),
              ),
            ),
          ),
          PositionedDirectional(
            top: -10.r,
            end: -10.r,
            child: IconButton.filled(
              onPressed: context.read<OrderChatCubit>().removePhoto,
              tooltip: Strings.orderChatRemovePhoto,
              iconSize: 14.r,
              constraints: BoxConstraints.tightFor(width: 26.r, height: 26.r),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: Palette.primaryDark,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClosedNote extends StatelessWidget {
  const _ClosedNote();

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md.w,
        vertical: AppSpacing.sm.h,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 40.r,
            height: 40.r,
            decoration: BoxDecoration(
              color: c.background,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.lock_rounded, size: 20.r, color: c.textSecondary),
          ),
          SizedBox(width: AppSpacing.sm.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  Strings.orderChatClosedTitle,
                  style: AppTextStyles.titleSmall(color: c.textPrimary),
                ),
                Text(
                  Strings.orderChatClosedBody,
                  style: AppTextStyles.caption(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
