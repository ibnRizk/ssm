import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/media/picked_photo.dart';
import '../../../../core/push/notification_target.dart';
import '../../../../core/push/push_payload.dart';
import '../../../../core/push/push_repository.dart';
import '../../../../core/realtime/realtime_event.dart';
import '../../../../core/realtime/realtime_repository.dart';
import '../../domain/entities/order_message.dart';
import '../../domain/repos/order_chat_repository.dart';
import 'order_chat_state.dart';

/// Screen-scoped (one per chat route): an order's conversation with its
/// store.
///
/// The socket and foreground pushes only say something changed; [sync] then
/// reads it from REST, which also marks the store's messages as read. While
/// the socket is down, it polls.
class OrderChatCubit extends Cubit<OrderChatState> {
  final int orderId;
  final OrderChatRepository repository;
  final RealtimeRepository realtime;
  final PushRepository push;
  final Duration pollInterval;
  final Timer Function(Duration interval, void Function(Timer) onTick)
  _periodicTimer;
  final DateTime Function() _now;

  OrderChatCubit({
    required this.orderId,
    required this.repository,
    required this.realtime,
    required this.push,
    this.pollInterval = const Duration(seconds: 10),
    Timer Function(Duration interval, void Function(Timer) onTick)
        periodicTimer =
        Timer.periodic,
    DateTime Function() now = DateTime.now,
  }) : _periodicTimer = periodicTimer,
       _now = now,
       super(const OrderChatLoading()) {
    // The message shows up here; a banner over it would only repeat it.
    push.silence(_target);
    _realtimeSub = realtime.events
        .where(_concernsThisChat)
        .listen((_) => sync());
    _pushSub = push.foregroundMessages
        .where((PushPayload payload) => payload.target == _target)
        .listen((_) => sync());
  }

  late final StreamSubscription<RealtimeEvent> _realtimeSub;
  late final StreamSubscription<PushPayload> _pushSub;
  Timer? _timer;
  bool _syncing = false;

  /// Something changed while a read was in flight: read once more.
  bool _syncAgain = false;
  bool _sending = false;
  int _noticeSeq = 0;
  int _localId = 0;

  NotificationTarget get _target => OrderChatTarget(orderId);

  bool _concernsThisChat(RealtimeEvent event) => switch (event) {
    OrderMessageCreated(orderId: final int id) => id == orderId,
    // Accepted, delivered, cancelled: the chat opens or closes.
    OrderStatusChanged(orderId: final int id) => id == orderId,
    RealtimeReconnected() => true,
    _ => false,
  };

  Future<void> load() async {
    emit(const OrderChatLoading());
    _syncing = true;
    final Either<Failure, OrderChatPage> result = await repository.getMessages(
      orderId,
    );
    _syncing = false;
    if (isClosed) return;
    emit(
      result.fold(
        OrderChatError.new,
        (OrderChatPage page) => OrderChatLoaded(
          canSend: page.canSend,
          storeName: page.otherPartyName,
          messages: page.messages,
          hasOlder: page.messages.length >= OrderChatRepository.pageSize,
        ),
      ),
    );
    if (state is! OrderChatLoaded) return;
    _startPolling();
    if (_syncAgain) await sync();
  }

  /// Catches up: new messages, the read marks on ours, and whether the chat
  /// is still open. A failure is silent — the next event or poll retries.
  Future<void> sync() async {
    _syncAgain = true;
    if (_syncing || state is! OrderChatLoaded) return;
    _syncing = true;
    try {
      while (_syncAgain && !isClosed) {
        _syncAgain = false;
        final OrderChatPage? page = await _latest();
        final OrderChatState current = state;
        if (isClosed || page == null || current is! OrderChatLoaded) return;
        emit(_merged(current, page));
      }
    } finally {
      _syncing = false;
    }
  }

  /// The latest page, plus whatever came between it and what's shown.
  Future<OrderChatPage?> _latest() async {
    final OrderChatPage? latest = (await repository.getMessages(
      orderId,
    )).fold((_) => null, (OrderChatPage page) => page);
    final OrderChatState current = state;
    if (latest == null || current is! OrderChatLoaded) return null;
    if (current.messages.isEmpty ||
        latest.messages.length < OrderChatRepository.pageSize) {
      return latest;
    }
    final List<OrderMessage> missed = <OrderMessage>[];
    int lastId = current.messages.last.id;
    while (lastId < latest.messages.first.id) {
      final List<OrderMessage>? next = (await repository.getMessages(
        orderId,
        afterId: lastId,
      )).fold((_) => null, (OrderChatPage page) => page.messages);
      // Merging with a hole would hide messages for good.
      if (next == null) return null;
      if (next.isEmpty) break;
      missed.addAll(next);
      lastId = next.last.id;
    }
    return OrderChatPage(
      canSend: latest.canSend,
      otherPartyName: latest.otherPartyName,
      messages: <OrderMessage>[...missed, ...latest.messages],
    );
  }

  OrderChatLoaded _merged(OrderChatLoaded current, OrderChatPage page) {
    final Set<int> known = <int>{
      for (final OrderMessage message in current.messages) message.id,
    };
    // A send that timed out may have been stored after all.
    final List<OutgoingMessage> outgoing = <OutgoingMessage>[
      ...current.outgoing,
    ];
    for (final OrderMessage message in page.messages) {
      if (known.contains(message.id)) continue;
      final int index = outgoing.indexWhere(
        (OutgoingMessage o) => o.failed && o.matches(message),
      );
      if (index >= 0) outgoing.removeAt(index);
    }
    return current.copyWith(
      canSend: page.canSend,
      storeName: page.otherPartyName,
      messages: _union(current.messages, page.messages),
      outgoing: outgoing,
      hasOlder:
          current.hasOlder ||
          (current.messages.isEmpty &&
              page.messages.length >= OrderChatRepository.pageSize),
      notice: current.notice,
    );
  }

  /// Both, by id, the [newer] copy winning; oldest first.
  static List<OrderMessage> _union(
    List<OrderMessage> older,
    List<OrderMessage> newer,
  ) {
    final Map<int, OrderMessage> byId = <int, OrderMessage>{
      for (final OrderMessage message in older) message.id: message,
      for (final OrderMessage message in newer) message.id: message,
    };
    return byId.values.toList()
      ..sort((OrderMessage a, OrderMessage b) => a.id.compareTo(b.id));
  }

  /// The page before the oldest message shown.
  Future<void> loadOlder() async {
    final OrderChatState current = state;
    if (current is! OrderChatLoaded ||
        !current.hasOlder ||
        current.loadingOlder ||
        current.messages.isEmpty) {
      return;
    }
    emit(current.copyWith(loadingOlder: true));
    final Either<Failure, OrderChatPage> result = await repository.getMessages(
      orderId,
      beforeId: current.messages.first.id,
    );
    final OrderChatState latest = state;
    if (isClosed || latest is! OrderChatLoaded) return;
    emit(
      result.fold(
        (Failure failure) => latest.copyWith(
          loadingOlder: false,
          notice: OrderChatActionFailed(++_noticeSeq, failure),
        ),
        (OrderChatPage page) => latest.copyWith(
          loadingOlder: false,
          hasOlder: page.messages.length >= OrderChatRepository.pageSize,
          messages: _union(page.messages, latest.messages),
        ),
      ),
    );
  }

  /// Attaches a photo to the next message. One the server would refuse
  /// isn't attached; the customer is told why instead.
  Future<void> pickPhoto(PhotoSource source) async {
    final OrderChatState current = state;
    if (current is! OrderChatLoaded || !current.canSend || current.picking) {
      return;
    }
    emit(current.copyWith(picking: true));
    final Either<Failure, PickedPhoto?> result = await repository.pickPhoto(
      source,
    );
    final OrderChatState latest = state;
    if (isClosed || latest is! OrderChatLoaded) return;
    emit(
      result.fold(
        (Failure failure) => latest.copyWith(
          picking: false,
          notice: OrderChatActionFailed(++_noticeSeq, failure),
        ),
        (PickedPhoto? photo) {
          final PhotoIssue? issue = photo?.issueFor(
            maxBytes: OrderMessage.maxPhotoBytes,
          );
          if (issue != null) {
            return latest.copyWith(
              picking: false,
              notice: OrderChatPhotoRejected(++_noticeSeq, issue),
            );
          }
          return latest.copyWith(
            picking: false,
            attachment: photo == null ? null : () => photo,
          );
        },
      ),
    );
  }

  void removePhoto() {
    final OrderChatState current = state;
    if (current is OrderChatLoaded) {
      emit(current.copyWith(attachment: () => null));
    }
  }

  /// Sends [text] with the attached photo, if any. The message shows at
  /// once and goes out in order behind any still being sent. False when
  /// there was nothing to send, or the chat is closed.
  bool send(String text) {
    final OrderChatState current = state;
    final String body = text.trim();
    if (current is! OrderChatLoaded ||
        !current.canSend ||
        (body.isEmpty && current.attachment == null)) {
      return false;
    }
    emit(
      current.copyWith(
        attachment: () => null,
        outgoing: <OutgoingMessage>[
          ...current.outgoing,
          OutgoingMessage(
            localId: ++_localId,
            body: body.isEmpty ? null : body,
            photo: current.attachment,
            createdAt: _now(),
          ),
        ],
      ),
    );
    unawaited(_sendQueued());
    return true;
  }

  /// Sends a failed message again — after checking it didn't arrive after
  /// all, since a timeout can't tell.
  Future<void> retry(int localId) async {
    await sync();
    final OrderChatState current = state;
    if (isClosed || current is! OrderChatLoaded || !current.canSend) return;
    emit(
      current.copyWith(
        outgoing: <OutgoingMessage>[
          for (final OutgoingMessage o in current.outgoing)
            o.localId == localId ? o.withFailed(false) : o,
        ],
      ),
    );
    await _sendQueued();
  }

  /// Drops a failed message.
  void discard(int localId) {
    final OrderChatState current = state;
    if (current is! OrderChatLoaded) return;
    emit(
      current.copyWith(
        outgoing: <OutgoingMessage>[
          for (final OutgoingMessage o in current.outgoing)
            if (o.localId != localId || !o.failed) o,
        ],
      ),
    );
  }

  Future<void> _sendQueued() async {
    if (_sending) return;
    _sending = true;
    try {
      while (!isClosed) {
        final OrderChatState current = state;
        if (current is! OrderChatLoaded) return;
        final OutgoingMessage? next = current.outgoing
            .where((OutgoingMessage o) => !o.failed)
            .firstOrNull;
        if (next == null) return;
        final Either<Failure, OrderMessage> result = await repository.send(
          orderId,
          body: next.body,
          photo: next.photo,
        );
        final OrderChatState latest = state;
        if (isClosed || latest is! OrderChatLoaded) return;
        emit(
          result.fold(
            (Failure failure) => _notSent(latest, next, failure),
            (OrderMessage message) => _sent(latest, next, message),
          ),
        );
      }
    } finally {
      _sending = false;
    }
  }

  OrderChatLoaded _sent(
    OrderChatLoaded current,
    OutgoingMessage sent,
    OrderMessage message,
  ) => current.copyWith(
    messages: _union(current.messages, <OrderMessage>[message]),
    outgoing: <OutgoingMessage>[
      for (final OutgoingMessage o in current.outgoing)
        if (o.localId != sent.localId) o,
    ],
    localPhotos: switch (sent.photo) {
      final PickedPhoto photo => <int, String>{
        ...current.localPhotos,
        message.id: photo.path,
      },
      null => null,
    },
  );

  OrderChatLoaded _notSent(
    OrderChatLoaded current,
    OutgoingMessage unsent,
    Failure failure,
  ) {
    final bool closed =
        failure is ConflictFailure && failure.code == orderChatClosedCode;
    return current.copyWith(
      canSend: closed ? false : null,
      outgoing: <OutgoingMessage>[
        for (final OutgoingMessage o in current.outgoing)
          // Closed: nothing queued behind it will get through either.
          closed || o.localId == unsent.localId ? o.withFailed(true) : o,
      ],
      // The closed bar already says why.
      notice: closed ? null : OrderChatActionFailed(++_noticeSeq, failure),
    );
  }

  /// The app went to the background.
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  /// Back in the foreground: catches up at once.
  Future<void> resume() async {
    if (state is! OrderChatLoaded) return;
    _startPolling();
    await sync();
  }

  void _startPolling() {
    _timer ??= _periodicTimer(pollInterval, (_) {
      if (!realtime.isConnected) unawaited(sync());
    });
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    push.unsilence(_target);
    await _realtimeSub.cancel();
    await _pushSub.cancel();
    return super.close();
  }
}
