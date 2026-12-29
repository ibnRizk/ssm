import '../../domain/entities/order_message.dart';
import '../cubit/order_chat_state.dart';

/// One bubble of the conversation: a stored message, or one still on its
/// way.
sealed class ChatEntry {
  /// A new day starts here — its date goes above the bubble.
  final bool startsDay;

  /// The last of a run from the same side — it carries the bubble's tail.
  final bool endsRun;

  const ChatEntry({required this.startsDay, required this.endsRun});

  bool get isMine;
  DateTime? get time;
}

final class StoredEntry extends ChatEntry {
  final OrderMessage message;

  const StoredEntry(
    this.message, {
    required super.startsDay,
    required super.endsRun,
  });

  @override
  bool get isMine => message.isMine;

  @override
  DateTime? get time => message.createdAt;
}

final class OutgoingEntry extends ChatEntry {
  final OutgoingMessage message;

  const OutgoingEntry(
    this.message, {
    required super.startsDay,
    required super.endsRun,
  });

  @override
  bool get isMine => true;

  @override
  DateTime? get time => message.createdAt;
}

/// The conversation's bubbles, newest first — the order a reversed list
/// builds in.
List<ChatEntry> chatEntries(
  List<OrderMessage> messages,
  List<OutgoingMessage> outgoing,
) {
  final List<(bool, DateTime?)> sides = <(bool, DateTime?)>[
    for (final OrderMessage m in messages) (m.isMine, m.createdAt),
    for (final OutgoingMessage o in outgoing) (true, o.createdAt),
  ];
  return <ChatEntry>[
    for (int i = sides.length - 1; i >= 0; i--)
      () {
        final bool startsDay =
            sides[i].$2 != null &&
            (i == 0 || !_sameDay(sides[i - 1].$2, sides[i].$2));
        final bool endsRun =
            i == sides.length - 1 ||
            sides[i + 1].$1 != sides[i].$1 ||
            !_sameDay(sides[i].$2, sides[i + 1].$2);
        return i < messages.length
            ? StoredEntry(messages[i], startsDay: startsDay, endsRun: endsRun)
            : OutgoingEntry(
                outgoing[i - messages.length],
                startsDay: startsDay,
                endsRun: endsRun,
              );
      }(),
  ];
}

bool _sameDay(DateTime? a, DateTime? b) =>
    a?.year == b?.year && a?.month == b?.month && a?.day == b?.day;
