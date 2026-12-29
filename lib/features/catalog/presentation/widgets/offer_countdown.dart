import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';

/// When an offer ends: its date while that's more than a day away, then a
/// live countdown. Calls [onEnded] once as it runs out.
class OfferCountdown extends StatefulWidget {
  final DateTime endsAt;
  final VoidCallback onEnded;

  const OfferCountdown({
    super.key,
    required this.endsAt,
    required this.onEnded,
  });

  static const Duration tickingWindow = Duration(days: 1);

  @override
  State<OfferCountdown> createState() => _OfferCountdownState();
}

class _OfferCountdownState extends State<OfferCountdown> {
  Timer? _timer;

  Duration get _left => widget.endsAt.difference(DateTime.now());

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(OfferCountdown old) {
    super.didUpdateWidget(old);
    if (old.endsAt != widget.endsAt) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// One wake-up a second in the last day; until then a single one, for
  /// when the countdown starts.
  void _schedule() {
    _timer?.cancel();
    final Duration wait = _left - OfferCountdown.tickingWindow;
    _timer = wait > Duration.zero
        ? Timer(wait, () {
            setState(() {});
            _schedule();
          })
        : Timer.periodic(const Duration(seconds: 1), (Timer timer) {
            if (_left > Duration.zero) {
              setState(() {});
            } else {
              timer.cancel();
              widget.onEnded();
            }
          });
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final Duration left = _left;
    final bool ticking = left <= OfferCountdown.tickingWindow;
    final Color color = ticking ? c.error : c.secondaryDark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ticking ? c.errorLight : c.secondaryLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.xs.w,
          vertical: 3.h,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              ticking ? Icons.timer_outlined : Icons.event_outlined,
              size: 13.r,
              color: color,
            ),
            SizedBox(width: AppSpacing.xxs.w),
            Flexible(
              child: Text(
                ticking
                    ? Strings.offerEndsIn(_clock(left))
                    : Strings.offerEndsOn(
                        DateFormat.MMMd(
                          Localizations.localeOf(context).languageCode,
                        ).format(widget.endsAt),
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label(color: color).copyWith(
                  // Digits of one width, so the ticking text doesn't jitter.
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// `02:14:33`, isolated so it reads left to right inside Arabic.
  static String _clock(Duration left) {
    final Duration d = left.isNegative ? Duration.zero : left;
    String two(int n) => n.toString().padLeft(2, '0');
    return '\u2066${two(d.inHours)}:${two(d.inMinutes % 60)}:'
        '${two(d.inSeconds % 60)}\u2069';
  }
}
