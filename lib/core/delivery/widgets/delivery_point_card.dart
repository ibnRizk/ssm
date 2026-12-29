import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_decorations.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../utils/failure_message.dart';
import '../../utils/values/strings.dart';
import '../delivery_point.dart';
import '../delivery_point_status.dart';

/// Where a delivery goes — the GPS fix by default, or a pin on the map —
/// with the two ways to change it, and who receives it. Pure rendering:
/// the screen's cubit owns [status] and does what the buttons ask.
class DeliveryPointCard extends StatelessWidget {
  final DeliveryPointStatus status;

  /// Null shows the customer's own name (or "You").
  final DeliveryRecipient? recipient;
  final VoidCallback onUseCurrentLocation;
  final VoidCallback onPickOnMap;

  /// Null hides the receiver line.
  final VoidCallback? onChangeRecipient;

  const DeliveryPointCard({
    super.key,
    required this.status,
    required this.onUseCurrentLocation,
    required this.onPickOnMap,
    this.recipient,
    this.onChangeRecipient,
  });

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool locating = status is DeliveryPointLocating;
    final bool fromGps = switch (status) {
      DeliveryPointReady(source: DeliveryPointSource.currentLocation) ||
      DeliverySpotReady(source: DeliveryPointSource.currentLocation) => true,
      _ => false,
    };
    return Container(
      width: double.infinity,
      decoration: AppDecorations.card(c),
      padding: EdgeInsets.all(AppSpacing.md.r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Location(status: status),
          SizedBox(height: AppSpacing.sm.h),
          Wrap(
            spacing: AppSpacing.sm.w,
            runSpacing: AppSpacing.xs.h,
            children: <Widget>[
              if (!fromGps)
                _Action(
                  icon: Icons.my_location_rounded,
                  label: Strings.deliveryUseCurrentLocation,
                  onTap: locating ? null : onUseCurrentLocation,
                ),
              _Action(
                icon: Icons.map_outlined,
                label: Strings.deliveryPickOnMap,
                onTap: locating ? null : onPickOnMap,
              ),
            ],
          ),
          if (onChangeRecipient case final VoidCallback onChange) ...<Widget>[
            Divider(color: c.border, height: AppSpacing.lg.h),
            _Receiver(text: _receiverText(), onChange: onChange),
          ],
        ],
      ),
    );
  }

  String _receiverText() {
    if (recipient case final DeliveryRecipient r) {
      return '${r.name} · ${r.phone}';
    }
    final DeliverySpot? spot = status.spot;
    final String? name = spot?.contactPersonName;
    final String? phone = spot?.contactPersonNumber;
    if (name == null) return Strings.deliveryReceiverYou;
    return phone == null ? name : '$name · $phone';
  }
}

class _Location extends StatelessWidget {
  final DeliveryPointStatus status;

  const _Location({required this.status});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final (
      Widget badge,
      String title,
      String? subtitle,
      Color? titleColor,
    ) = switch (status) {
      DeliveryPointNone() => (
        _Badge(icon: Icons.location_on, color: c.secondary),
        Strings.checkoutNoDeliveryLocation,
        null,
        null,
      ),
      DeliveryPointLocating() => (
        SizedBox.square(
          dimension: 40.r,
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        Strings.deliveryLocating,
        null,
        null,
      ),
      DeliveryPointReady(:final DeliverySpot spot, :final source) ||
      DeliverySpotReady(:final DeliverySpot spot, :final source) => (
        _Badge(icon: Icons.location_on, color: c.secondary),
        spot.address,
        switch (source) {
          DeliveryPointSource.currentLocation =>
            Strings.deliveryCurrentLocation,
          DeliveryPointSource.mapPin => Strings.deliveryMapPin,
        },
        null,
      ),
      final DeliveryPointFailed failed => (
        _Badge(icon: Icons.location_off_outlined, color: c.error),
        failed.outOfZone
            ? Strings.deliveryOutOfZone
            : failed.failure.userMessage,
        null,
        c.error,
      ),
    };
    return Row(
      children: <Widget>[
        badge,
        SizedBox(width: AppSpacing.sm.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: AppTextStyles.titleSmall(
                  color: titleColor ?? c.textPrimary,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle case final String subtitle) ...<Widget>[
                SizedBox(height: 2.h),
                Text(
                  subtitle,
                  style: AppTextStyles.caption(color: c.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _Badge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 40.r,
    height: 40.r,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, color: color, size: 20.r),
  );
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _Action({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: c.secondary,
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs.w),
        visualDensity: VisualDensity.compact,
      ),
      icon: Icon(icon, size: 18.r),
      label: Text(label, style: AppTextStyles.body(color: c.secondary)),
    );
  }
}

class _Receiver extends StatelessWidget {
  final String text;
  final VoidCallback onChange;

  const _Receiver({required this.text, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Row(
      children: <Widget>[
        Icon(Icons.person_outline, size: 20.r, color: c.textSecondary),
        SizedBox(width: AppSpacing.xs.w),
        Text(
          '${Strings.deliveryReceiverLabel}: ',
          style: AppTextStyles.body(color: c.textSecondary),
        ),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.body(color: c.textPrimary),
          ),
        ),
        GestureDetector(
          onTap: onChange,
          child: Text(
            Strings.deliveryChange,
            style: AppTextStyles.titleSmall(color: c.secondary),
          ),
        ),
      ],
    );
  }
}
