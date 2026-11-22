import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../domain/entities/support_info.dart';

/// The FAQs as an accordion — each answer opens under its question.
class SupportFaqList extends StatelessWidget {
  final List<SupportFaq> faqs;

  const SupportFaqList({super.key, required this.faqs});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      decoration: AppDecorations.card(c),
      clipBehavior: Clip.antiAlias,
      // The tiles paint their ink on the nearest Material — it must sit
      // inside the card's coloured box, not behind it.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: <Widget>[
            for (int i = 0; i < faqs.length; i++) ...<Widget>[
              if (i > 0) Divider(height: 1, color: c.border),
              // Expansion is the tile's own local UI state.
              Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: PageStorageKey<String>('faq-$i'),
                  tilePadding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.md.w,
                  ),
                  childrenPadding: EdgeInsets.fromLTRB(
                    AppSpacing.md.w,
                    0,
                    AppSpacing.md.w,
                    AppSpacing.md.h,
                  ),
                  iconColor: c.secondary,
                  collapsedIconColor: c.textHint,
                  expandedAlignment: AlignmentDirectional.centerStart,
                  title: Text(
                    faqs[i].question,
                    style: AppTextStyles.titleSmall(color: c.textPrimary),
                  ),
                  children: <Widget>[
                    Text(
                      faqs[i].answer,
                      style: AppTextStyles.body(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
