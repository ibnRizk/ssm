import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/media/widgets/full_screen_photo.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/extension.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/order_chat_images_cubit.dart';

/// The rounded square every chat photo sits in: the [image], or [child]
/// while there is none.
class ChatPhotoFrame extends StatelessWidget {
  static double get side => 220.r;

  final ImageProvider? image;
  final Widget? child;
  final VoidCallback? onTap;

  const ChatPhotoFrame({super.key, this.image, this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final ImageProvider? image = this.image;
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14.r),
        child: Container(
          width: side,
          height: side,
          color: c.background,
          child: image == null
              ? child
              : Image(
                  image: ResizeImage.resizeIfNeeded(
                    side.cacheSize(context),
                    null,
                    image,
                  ),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.broken_image_outlined, color: c.textHint),
                ),
        ),
      ),
    );
  }
}

/// A stored message's photo, fetched when its bubble first shows. Stateful
/// only to ask for it once.
class RemoteChatPhoto extends StatefulWidget {
  final int messageId;

  const RemoteChatPhoto({super.key, required this.messageId});

  @override
  State<RemoteChatPhoto> createState() => _RemoteChatPhotoState();
}

class _RemoteChatPhotoState extends State<RemoteChatPhoto> {
  @override
  void initState() {
    super.initState();
    context.read<OrderChatImagesCubit>().load(widget.messageId);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<OrderChatImagesCubit, OrderChatImagesState, ChatImage?>(
      selector: (OrderChatImagesState state) => state.of(widget.messageId),
      builder: (BuildContext context, ChatImage? image) => switch (image) {
        ChatImageReady(:final bytes) => ChatPhotoFrame(
          image: MemoryImage(bytes),
          onTap: () => showFullScreenPhoto(context, MemoryImage(bytes)),
        ),
        ChatImageFailed() => ChatPhotoFrame(
          onTap: () =>
              context.read<OrderChatImagesCubit>().load(widget.messageId),
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.md.r),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.refresh_rounded, color: c.textSecondary),
                SizedBox(height: AppSpacing.xs.h),
                Text(
                  Strings.orderChatPhotoFailed,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
        ChatImageLoading() || null => const ChatPhotoFrame(
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      },
    );
  }
}
