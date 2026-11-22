import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/pharmacy_request_cubit.dart';
import '../cubit/pharmacy_request_state.dart';

/// The attached prescription — fetched with the customer's token (it's
/// private), shown as a thumbnail that opens full screen. A failed fetch
/// offers a retry.
class PharmacyPrescriptionPreview extends StatelessWidget {
  const PharmacyPrescriptionPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return BlocSelector<
      PharmacyRequestCubit,
      PharmacyRequestState,
      PrescriptionPreview
    >(
      selector: (PharmacyRequestState state) => state is PharmacyRequestLoaded
          ? state.prescription
          : const PrescriptionNotLoaded(),
      builder: (BuildContext context, PrescriptionPreview preview) {
        final Widget content = switch (preview) {
          PrescriptionReady(:final bytes) => GestureDetector(
            onTap: () => _openFull(context, preview),
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _Placeholder(
                icon: Icons.broken_image_outlined,
                text: Strings.pharmacyRequestPrescriptionFailed,
              ),
            ),
          ),
          PrescriptionFailed() => InkWell(
            onTap: () =>
                context.read<PharmacyRequestCubit>().loadPrescription(),
            child: _Placeholder(
              icon: Icons.refresh_rounded,
              text: Strings.pharmacyRequestPrescriptionFailed,
            ),
          ),
          PrescriptionNotLoaded() || PrescriptionLoading() => const Center(
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              Strings.pharmacyRequestPrescriptionLabel,
              style: AppTextStyles.caption(color: c.textSecondary),
            ),
            SizedBox(height: AppSpacing.xs.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md.r),
              child: Container(
                height: 160.h,
                width: double.infinity,
                color: c.background,
                child: content,
              ),
            ),
          ],
        );
      },
    );
  }

  static void _openFull(BuildContext context, PrescriptionReady preview) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.memory(preview.bytes)),
              ),
            ),
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 8,
              end: 8,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Placeholder({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, color: c.textHint, size: 28.r),
          SizedBox(height: AppSpacing.xxs.h),
          Text(text, style: AppTextStyles.caption(color: c.textSecondary)),
        ],
      ),
    );
  }
}
