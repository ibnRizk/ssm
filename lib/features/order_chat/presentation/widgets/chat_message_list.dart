import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_decorations.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/values/strings.dart';
import '../cubit/order_chat_cubit.dart';
import '../cubit/order_chat_state.dart';
import '../utils/chat_entries.dart';
import '../utils/order_chat_labels.dart';
import 'chat_bubble.dart';

/// The conversation, resting on its newest message. Scrolling up loads
/// older pages and offers a way back down. Stateful for the scroll position
/// only.
class ChatMessageList extends StatefulWidget {
  final OrderChatLoaded state;

  const ChatMessageList({super.key, required this.state});

  @override
  State<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends State<ChatMessageList> {
  /// How near the oldest message the next page is asked for.
  static const double _loadAhead = 400;

  /// How far up before the way back down shows.
  static const double _awayFromLatest = 300;

  late final ScrollController _scroll;
  final ValueNotifier<bool> _away = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController()..addListener(_onScroll);
  }

  @override
  void didUpdateWidget(ChatMessageList old) {
    super.didUpdateWidget(old);
    // The customer just sent one: show it, wherever they had scrolled.
    if (widget.state.outgoing.length > old.state.outgoing.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toLatest());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _away.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Reversed: 0 is the newest message, the far end the oldest.
    final ScrollPosition position = _scroll.position;
    _away.value = position.pixels > _awayFromLatest;
    if (position.extentAfter < _loadAhead) {
      context.read<OrderChatCubit>().loadOlder();
    }
  }

  void _toLatest() {
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final OrderChatLoaded state = widget.state;
    final List<ChatEntry> entries = chatEntries(state.messages, state.outgoing);
    return Stack(
      children: <Widget>[
        ListView.builder(
          controller: _scroll,
          reverse: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.screen.w,
            vertical: AppSpacing.sm.h,
          ),
          itemCount: entries.length + (state.loadingOlder ? 1 : 0),
          itemBuilder: (BuildContext context, int index) {
            if (index == entries.length) {
              return Padding(
                padding: EdgeInsets.all(AppSpacing.sm.r),
                child: const Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final ChatEntry entry = entries[index];
            return Column(
              key: ValueKey<String>(switch (entry) {
                StoredEntry(:final message) => 'm${message.id}',
                OutgoingEntry(:final message) => 'o${message.localId}',
              }),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (entry.startsDay) _DayChip(day: entry.time!),
                ChatBubble(
                  entry: entry,
                  canRetry: state.canSend,
                  localPhoto: switch (entry) {
                    StoredEntry(:final message) =>
                      state.localPhotos[message.id],
                    OutgoingEntry() => null,
                  },
                ),
              ],
            );
          },
        ),
        PositionedDirectional(
          bottom: AppSpacing.sm.h,
          end: AppSpacing.md.w,
          child: ValueListenableBuilder<bool>(
            valueListenable: _away,
            builder: (BuildContext context, bool away, _) => away
                ? _LatestButton(onPressed: _toLatest)
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

class _LatestButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _LatestButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return DecoratedBox(
      decoration: AppDecorations.card(c, radius: AppRadius.pill),
      child: IconButton(
        onPressed: onPressed,
        tooltip: Strings.orderChatLatest,
        icon: Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 24.r,
          color: c.textPrimary,
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final DateTime day;

  const _DayChip({required this.day});

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Center(
      child: Container(
        margin: EdgeInsets.symmetric(vertical: AppSpacing.sm.h),
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.sm.w,
          vertical: AppSpacing.xxs.h,
        ),
        decoration: BoxDecoration(
          color: c.border.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          chatDayLabel(
            day,
            now: DateTime.now(),
            languageCode: Localizations.localeOf(context).languageCode,
          ),
          style: AppTextStyles.label(color: c.textSecondary),
        ),
      ),
    );
  }
}
