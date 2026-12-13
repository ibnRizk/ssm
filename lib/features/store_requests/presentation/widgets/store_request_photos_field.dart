import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/media/picked_photo.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';

/// The attached photos as thumbnails, each removable, and an "add" tile
/// while more fit.
class StoreRequestPhotosField extends StatelessWidget {
  final List<PickedPhoto> photos;
  final bool canAdd;
  final bool picking;
  final VoidCallback onAdd;
  final ValueChanged<PickedPhoto> onRemove;

  const StoreRequestPhotosField({
    super.key,
    required this.photos,
    required this.canAdd,
    required this.picking,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final double size = 88.r;
    return Wrap(
      spacing: AppSpacing.sm.w,
      runSpacing: AppSpacing.sm.h,
      children: <Widget>[
        for (final PickedPhoto photo in photos)
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md.r),
                child: Image.file(
                  File(photo.path),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  // Decode at the shown size, not the photo's full size.
                  cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                ),
              ),
              PositionedDirectional(
                top: -6.r,
                end: -6.r,
                child: GestureDetector(
                  onTap: () => onRemove(photo),
                  child: CircleAvatar(
                    radius: 12.r,
                    backgroundColor: c.error,
                    child: Icon(
                      Icons.close_rounded,
                      size: 16.r,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (canAdd)
          InkWell(
            onTap: picking ? null : onAdd,
            borderRadius: BorderRadius.circular(AppRadius.md.r),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(AppRadius.md.r),
                border: Border.all(color: c.border),
              ),
              child: picking
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.add_a_photo_outlined,
                          color: c.secondary,
                          size: 24.r,
                        ),
                        SizedBox(height: AppSpacing.xxs.h),
                        Text(
                          Strings.storeRequestAddPhoto,
                          style: AppTextStyles.caption(color: c.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
            ),
          ),
      ],
    );
  }
}
