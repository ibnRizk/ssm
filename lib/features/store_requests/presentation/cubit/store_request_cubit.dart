import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/push/push_payload.dart';
import '../../../../core/push/push_repository.dart';
import '../../../../core/realtime/realtime_event.dart';
import '../../../../core/realtime/realtime_repository.dart';
import '../../../../core/utils/uuid.dart';
import '../../domain/entities/store_request_details.dart';
import '../../domain/repos/store_requests_repository.dart';
import 'store_request_signal.dart';
import 'store_request_state.dart';

/// One store request — its quote, and the customer's answer. Screen-scoped
/// (provided at the store-request route, per id).
///
/// With [realtime] and [push], a notification about this request (the
/// store priced or declined it, the quote expired) refetches it — from the
/// socket or a foreground push, whichever arrives — as does a socket
/// reconnect. REST stays the source of truth.
class StoreRequestCubit extends Cubit<StoreRequestState> {
  final int requestId;
  final StoreRequestsRepository repository;
  final String Function() newIdempotencyKey;

  StoreRequestCubit({
    required this.requestId,
    required this.repository,
    RealtimeRepository? realtime,
    PushRepository? push,
    this.newIdempotencyKey = uuidV4,
  }) : super(const StoreRequestLoading()) {
    _subs = <StreamSubscription<void>>[
      ?realtime?.events
          .where(
            (RealtimeEvent e) =>
                e is RealtimeReconnected ||
                (StoreRequestSignal.ofEvent(e)?.concerns(requestId) ?? false),
          )
          .listen((_) => unawaited(refresh())),
      ?push?.foregroundMessages
          .where(
            (PushPayload p) =>
                StoreRequestSignal.ofPush(p)?.concerns(requestId) ?? false,
          )
          .listen((_) => unawaited(refresh())),
    ];
  }

  late final List<StreamSubscription<void>> _subs;
  bool _fetching = false;
  int _seq = 0;

  /// Kept while an acceptance's outcome is unknown, so tapping again can't
  /// create a second order.
  String? _acceptKey;

  /// The first load; shows a spinner, and a retryable error.
  Future<void> load() async {
    emit(const StoreRequestLoading());
    await _fetch(showFailure: true);
  }

  /// Keeps the request on screen; a failure becomes a
  /// [StoreRequestRefreshFailed] notice. Ignored while a fetch is running.
  Future<void> refresh() => _fetch(showFailure: false);

  Future<void> _fetch({required bool showFailure}) async {
    if (_fetching) return;
    _fetching = true;
    final Either<Failure, StoreRequestDetails> result = await repository
        .getRequest(requestId);
    _fetching = false;
    if (isClosed) return;
    final StoreRequestState current = state;
    result.fold(
      (Failure failure) {
        if (current is StoreRequestLoaded) {
          if (!showFailure) {
            emit(
              current.copyWith(
                notice: StoreRequestRefreshFailed(++_seq, failure),
              ),
            );
          }
        } else {
          emit(StoreRequestError(failure));
        }
      },
      (StoreRequestDetails request) {
        final StoreRequestLoaded next = current is StoreRequestLoaded
            ? current.copyWith(request: request)
            : StoreRequestLoaded(request: request);
        emit(next);
        if (request.photoIndexes.isNotEmpty &&
            next.photos is StoreRequestPhotosNotLoaded) {
          unawaited(loadPhotos());
        }
      },
    );
  }

  /// Fetches the attached photos for the preview. Again after a failure —
  /// the preview offers it.
  Future<void> loadPhotos() async {
    final StoreRequestState current = state;
    if (current is! StoreRequestLoaded ||
        current.request.photoIndexes.isEmpty ||
        current.photos is StoreRequestPhotosLoading ||
        current.photos is StoreRequestPhotosReady) {
      return;
    }
    emit(current.copyWith(photos: const StoreRequestPhotosLoading()));
    final List<Either<Failure, Uint8List>> results =
        await Future.wait(<Future<Either<Failure, Uint8List>>>[
          for (final int index in current.request.photoIndexes)
            repository.getImage(requestId, index),
        ]);
    if (isClosed) return;
    final StoreRequestState latest = state;
    if (latest is! StoreRequestLoaded) return;
    final List<Uint8List> images = <Uint8List>[
      for (final Either<Failure, Uint8List> r in results)
        if (r.getOrElse(() => Uint8List(0)) case final Uint8List bytes
            when bytes.isNotEmpty)
          bytes,
    ];
    final Failure? firstFailure = results
        .map((Either<Failure, Uint8List> r) => r.fold((f) => f, (_) => null))
        .whereType<Failure>()
        .firstOrNull;
    emit(
      latest.copyWith(
        photos: images.isNotEmpty
            ? StoreRequestPhotosReady(images)
            : StoreRequestPhotosFailed(firstFailure ?? const ServerFailure()),
      ),
    );
  }

  /// Accepts for cash on delivery. To pay online the quote must *not* be
  /// accepted: the server accepts it by itself once it's paid.
  Future<void> acceptQuote() => _act(StoreRequestAction.accepting);

  /// The online payment ended. [orderId] is the order a paid quote became.
  /// Otherwise the request is re-read — it may be paid all the same.
  Future<void> onPaymentEnded({
    required bool unconfirmed,
    int? orderId,
  }) async {
    final StoreRequestState current = state;
    if (isClosed || current is! StoreRequestLoaded) return;
    emit(
      current.copyWith(
        paymentUnconfirmed: unconfirmed,
        notice: orderId == null ? null : StoreQuoteAccepted(++_seq, orderId),
      ),
    );
    await refresh();
  }

  /// [reason] is optional; blank counts as none.
  Future<void> rejectQuote({String? reason}) =>
      _act(StoreRequestAction.rejecting, reason: reason);

  Future<void> cancel() => _act(StoreRequestAction.cancelling);

  /// One answer at a time, and only one the request still allows. A
  /// refusal refetches, so the screen shows where the request really is.
  Future<void> _act(StoreRequestAction action, {String? reason}) async {
    final StoreRequestState current = state;
    if (current is! StoreRequestLoaded || current.isBusy) return;
    final StoreRequestDetails request = current.request;
    final bool allowed = switch (action) {
      StoreRequestAction.accepting ||
      StoreRequestAction.rejecting when current.paymentUnconfirmed => false,
      StoreRequestAction.accepting ||
      StoreRequestAction.rejecting => request.awaitsCustomer,
      StoreRequestAction.cancelling => request.canCancel,
      StoreRequestAction.none => false,
    };
    if (!allowed) return;
    emit(current.copyWith(action: action));

    final Either<Failure, StoreRequestNotice> outcome = switch (action) {
      StoreRequestAction.accepting => await _accept(),
      StoreRequestAction.rejecting => (await repository.rejectQuote(
        requestId,
        reason: switch (reason?.trim()) {
          final String r when r.isNotEmpty => r,
          _ => null,
        },
      )).map((_) => StoreQuoteRejected(++_seq)),
      _ => (await repository.cancel(
        requestId,
      )).map((_) => StoreRequestCancelled(++_seq)),
    };
    if (isClosed) return;
    final StoreRequestState latest = state;
    if (latest is! StoreRequestLoaded) return;

    emit(
      latest.copyWith(
        action: StoreRequestAction.none,
        notice: outcome.fold(
          (Failure failure) => StoreRequestActionRefused(
            ++_seq,
            failure,
            outdated: _isOutdated(failure),
            quoteUnavailable:
                _codeOf(failure) == StoreRequestErrorCode.quoteNotActionable,
          ),
          (StoreRequestNotice notice) => notice,
        ),
      ),
    );
    // The request moved on, or the screen was out of date.
    await refresh();
  }

  Future<Either<Failure, StoreRequestNotice>> _accept() async {
    final String key = _acceptKey ??= newIdempotencyKey();
    final Either<Failure, StoreQuoteAcceptance> result = await repository
        .acceptQuote(requestId, idempotencyKey: key);
    if (!result.fold(_outcomeUnknown, (_) => false)) _acceptKey = null;
    return result.map(
      (StoreQuoteAcceptance a) => StoreQuoteAccepted(++_seq, a.orderId),
    );
  }

  static String? _codeOf(Failure failure) => switch (failure) {
    ServerFailure(:final code) ||
    ForbiddenFailure(:final code) ||
    ConflictFailure(:final code) => code,
    _ => null,
  };

  static bool _isOutdated(Failure failure) => switch (_codeOf(failure)) {
    StoreRequestErrorCode.quoteNotActionable ||
    StoreRequestErrorCode.notCancellable => true,
    _ => false,
  };

  static bool _outcomeUnknown(Failure failure) => switch (failure) {
    NetworkFailure() => true,
    ServerFailure(:final String? code) => code == null,
    _ => false,
  };

  @override
  Future<void> close() async {
    for (final StreamSubscription<void> sub in _subs) {
      await sub.cancel();
    }
    return super.close();
  }
}
