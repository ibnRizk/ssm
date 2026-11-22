import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/contact_links.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/app_snack_bar.dart';

/// One way to reach support. Tapping opens the dialer, WhatsApp or the mail
/// app; the address row has nothing to open.
class SupportContactTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  /// Null for a row that only shows [value].
  final Uri? link;

  const SupportContactTile._({
    required this.icon,
    required this.title,
    required this.value,
    this.link,
  });

  factory SupportContactTile.phone(String phone) => SupportContactTile._(
    icon: Icons.call_rounded,
    title: Strings.supportCall,
    value: phone,
    link: ContactLinks.phone(phone),
  );

  factory SupportContactTile.whatsApp(String phone) => SupportContactTile._(
    icon: Icons.chat_rounded,
    title: Strings.supportWhatsApp,
    value: phone,
    link: ContactLinks.whatsApp(phone),
  );

  factory SupportContactTile.email(String email) => SupportContactTile._(
    icon: Icons.mail_rounded,
    title: Strings.supportEmail,
    value: email,
    link: ContactLinks.email(email),
  );

  factory SupportContactTile.address(String address) => SupportContactTile._(
    icon: Icons.location_on_rounded,
    title: Strings.supportAddress,
    value: address,
  );

  Future<void> _open(BuildContext context) async {
    final Uri? uri = link;
    if (uri == null) return;
    bool opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      showAppSnackBar(
        context: context,
        message: Strings.supportOpenFailed,
        type: ToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final bool actionable = link != null;
    return InkWell(
      onTap: actionable ? () => _open(context) : null,
      borderRadius: BorderRadius.circular(AppRadius.lg.r),
      child: Padding(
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
                color: c.secondaryLight,
                borderRadius: BorderRadius.circular(AppRadius.md.r),
              ),
              child: Icon(icon, color: c.secondary, size: 20.r),
            ),
            SizedBox(width: AppSpacing.sm.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: AppTextStyles.caption(color: c.textSecondary),
                  ),
                  SizedBox(height: 2.h),
                  // Numbers and addresses read left-to-right inside RTL.
                  Text(
                    value,
                    style: AppTextStyles.titleSmall(color: c.textPrimary),
                    textDirection: icon == Icons.location_on_rounded
                        ? null
                        : TextDirection.ltr,
                  ),
                ],
              ),
            ),
            if (actionable)
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left
                    : Icons.chevron_right,
                color: c.textHint,
              ),
          ],
        ),
      ),
    );
  }
}
