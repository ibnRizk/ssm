import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/push/notification_target.dart';
import '../../../../core/push/push_payload.dart';
import '../../../../core/push/push_repository.dart';
import '../../../../core/realtime/realtime_event.dart';
import '../../../../core/realtime/realtime_repository.dart';

/// App-wide: how many store messages arrived per order since its chat was
/// last open — the badge on the chat button.
///
/// The API has no unread count (and reading the messages marks them read),
/// so this counts what arrives while the app runs: over the socket, or by
/// foreground pushes while the socket is down — never both, since a push
/// doesn't say which message it's about.
class OrderChatUnreadCubit extends Cubit<OrderChatUnreadState> {
  OrderChatUnreadCubit({
    required RealtimeRepository realtime,
    required PushRepository push,

    /// Fires when the session ends; the next customer starts from zero.
    required Stream<void> signedOut,
  }) : super(const OrderChatUnreadState()) {
    _subs = <StreamSubscription<dynamic>>[
      realtime.events.listen((RealtimeEvent event) {
        if (event is OrderMessageCreated && !event.fromCustomer) {
          _add(event.orderId);
        }
      }),
      push.foregroundMessages.listen((PushPayload payload) {
        if (payload.target case OrderChatTarget(
          :final int orderId,
        ) when !realtime.isConnected) {
          _add(orderId);
        }
      }),
      signedOut.listen((_) => emit(const OrderChatUnreadState())),
    ];
  }

  late final List<StreamSubscription<dynamic>> _subs;
  final Set<int> _open = <int>{};

  /// The order's chat is on screen: its messages are read.
  void opened(int orderId) {
    _open.add(orderId);
    emit(state.withCount(orderId, 0));
  }

  void closed(int orderId) => _open.remove(orderId);

  void _add(int orderId) {
    if (_open.contains(orderId)) return;
    emit(state.withCount(orderId, state.of(orderId) + 1));
  }

  @override
  Future<void> close() async {
    for (final StreamSubscription<dynamic> sub in _subs) {
      await sub.cancel();
    }
    return super.close();
  }
}

class OrderChatUnreadState extends Equatable {
  final Map<int, int> _counts;

  const OrderChatUnreadState([this._counts = const <int, int>{}]);

  int of(int orderId) => _counts[orderId] ?? 0;

  OrderChatUnreadState withCount(int orderId, int count) =>
      OrderChatUnreadState(<int, int>{..._counts, orderId: count});

  @override
  List<Object?> get props => [_counts];
}
