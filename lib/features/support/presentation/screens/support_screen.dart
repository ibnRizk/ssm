import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/failure_message.dart';
import '../../../../core/utils/values/strings.dart';
import '../../../../core/widgets/error_text.dart';
import '../../../../core/widgets/no_data_found.dart';
import '../../../../core/widgets/simple_app_bar.dart';
import '../../domain/entities/support_info.dart';
import '../cubit/support_cubit.dart';
import '../cubit/support_state.dart';
import '../widgets/support_contact_tile.dart';
import '../widgets/support_faq_list.dart';

/// Help & support — pushed from the Account tab, open to guests too (the
/// endpoint is public). Every row is optional: what the platform hasn't
/// filled in isn't shown.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: SimpleAppBar(
        title: Strings.accountHelpTitle,
        onBack: () => context.pop(),
      ),
      body: SafeArea(
        child: BlocBuilder<SupportCubit, SupportState>(
          builder: (BuildContext context, SupportState state) =>
              switch (state) {
                SupportLoading() => const Center(
                  child: CircularProgressIndicator(),
                ),
                SupportError(:final failure) => ErrorText(
                  message: failure.userMessage,
                  onRetry: () => context.read<SupportCubit>().load(),
                ),
                SupportLoaded(:final SupportInfo info) => RefreshIndicator(
                  onRefresh: () => context.read<SupportCubit>().load(),
                  child: info.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: <Widget>[
                            SizedBox(height: 120.h),
                            NoDataFound(text: Strings.supportEmpty),
                          ],
                        )
                      : _SupportContent(info),
                ),
              },
        ),
      ),
    );
  }
}

class _SupportContent extends StatelessWidget {
  final SupportInfo info;

  const _SupportContent(this.info);

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen.w,
        AppSpacing.lg.h,
        AppSpacing.screen.w,
        AppSpacing.xxl.h,
      ),
      children: <Widget>[
        _Intro(name: info.businessName),
        if (info.hasContact) ...<Widget>[
          SizedBox(height: AppSpacing.lg.h),
          _SectionTitle(Strings.supportContactTitle),
          Container(
            decoration: AppDecorations.card(c),
            clipBehavior: Clip.antiAlias,
            // The rows' ink paints on this Material, inside the card.
            child: Material(
              type: MaterialType.transparency,
              child: Column(children: _contactTiles(info)),
            ),
          ),
        ],
        if (info.workingHours case final String hours) ...<Widget>[
          SizedBox(height: AppSpacing.lg.h),
          _SectionTitle(Strings.supportWorkingHours),
          Container(
            decoration: AppDecorations.card(c),
            padding: EdgeInsets.all(AppSpacing.md.r),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.schedule_rounded, color: c.secondary, size: 22.r),
                SizedBox(width: AppSpacing.sm.w),
                Expanded(
                  child: Text(
                    hours,
                    style: AppTextStyles.body(color: c.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (info.faqs.isNotEmpty) ...<Widget>[
          SizedBox(height: AppSpacing.lg.h),
          _SectionTitle(Strings.supportFaqTitle),
          SupportFaqList(faqs: info.faqs),
        ],
      ],
    );
  }

  /// Call, WhatsApp, email, address — only the ones filled in, with a
  /// divider between each.
  static List<Widget> _contactTiles(SupportInfo info) {
    final List<Widget> tiles = <Widget>[
      if (info.phone case final String phone) SupportContactTile.phone(phone),
      if (info.whatsapp case final String whatsapp)
        SupportContactTile.whatsApp(whatsapp),
      if (info.email case final String email) SupportContactTile.email(email),
      if (info.address case final String address)
        SupportContactTile.address(address),
    ];
    return <Widget>[
      for (int i = 0; i < tiles.length; i++) ...<Widget>[
        if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
        tiles[i],
      ],
    ];
  }
}

class _Intro extends StatelessWidget {
  final String? name;

  const _Intro({this.name});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      padding: EdgeInsets.all(AppSpacing.lg.r),
      decoration: BoxDecoration(
        color: c.primary,
        borderRadius: BorderRadius.circular(AppRadius.lg.r),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.support_agent_rounded, color: Colors.white, size: 40.r),
          SizedBox(width: AppSpacing.md.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name ?? Strings.accountHelpTitle,
                  style: AppTextStyles.title(color: Colors.white),
                ),
                SizedBox(height: AppSpacing.xxs.h),
                Text(
                  Strings.accountHelpSubtitle,
                  style: AppTextStyles.body(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.sm.h),
      child: Text(
        text,
        style: AppTextStyles.titleSmall(color: context.colors.textPrimary),
      ),
    );
  }
}
