import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/push/notification_target.dart';
import '../../../../core/realtime/realtime_event.dart';
import '../../../../core/realtime/realtime_repository.dart';
import '../../domain/entities/pharmacy_request_details.dart';
import '../../domain/repos/pharmacy_requests_repository.dart';
import 'pharmacy_request_state.dart';

/// One pharmacy request — its quote, and the customer's answer. Screen-
/// scoped (provided at the pharmacy-request route, per id).
///
/// With [realtime], a new inbox notification about this request (the
/// pharmacy priced or declined it) refetches it, as does a socket
/// reconnect. REST stays the source of truth.
class PharmacyRequestCubit extends Cubit<PharmacyRequestState> {
  final int requestId;
  final PharmacyRequestsRepository repository;

  PharmacyRequestCubit({
    required this.requestId,
    required this.repository,
    RealtimeRepository? realtime,
  }) : super(const PharmacyRequestLoading()) {
    _realtimeSub = realtime?.events.where(_concernsThisRequest).listen((_) {
      unawaited(refresh());
    });
  }

  StreamSubscription<RealtimeEvent>? _realtimeSub;
  bool _fetching = false;
  int _seq = 0;

  bool _concernsThisRequest(RealtimeEvent event) => switch (event) {
    NotificationCreated(:final type, :final entityType, :final entityId) =>
      switch (NotificationTarget.resolve(
        entityType: entityType,
        entityId: entityId,
        type: type,
      )) {
        PharmacyRequestTarget(:final int requestId) =>
          requestId == this.requestId,
        // A pharmacy notification that didn't say which request.
        InboxTarget() =>
          type?.toLowerCase().startsWith('ssm.pharmacy.') ?? false,
        _ => false,
      },
    RealtimeReconnected() => true,
    _ => false,
  };

  /// The first load; shows a spinner, and a retryable error.
  Future<void> load() async {
    emit(const PharmacyRequestLoading());
    await _fetch(showFailure: true);
  }

  /// Keeps the request on screen; a failure becomes a [RefreshFailed]
  /// notice. Ignored while a fetch is already running.
  Future<void> refresh() => _fetch(showFailure: false);

  Future<void> _fetch({required bool showFailure}) async {
    if (_fetching) return;
    _fetching = true;
    final Either<Failure, PharmacyRequestDetails> result = await repository
        .getRequest(requestId);
    _fetching = false;
    if (isClosed) return;
    final PharmacyRequestState current = state;
    result.fold(
      (Failure failure) {
        if (current is PharmacyRequestLoaded) {
          if (!showFailure) {
            emit(current.copyWith(notice: RefreshFailed(++_seq, failure)));
          }
        } else {
          emit(PharmacyRequestError(failure));
        }
      },
      (PharmacyRequestDetails request) {
        final PharmacyRequestLoaded next = current is PharmacyRequestLoaded
            ? current.copyWith(request: request)
            : PharmacyRequestLoaded(request: request);
        emit(next);
        if (request.hasPrescription &&
            next.prescription is PrescriptionNotLoaded) {
          unawaited(loadPrescription());
        }
      },
    );
  }

  /// Fetches the attached prescription for the preview. Again after a
  /// failure — the preview offers it.
  Future<void> loadPrescription() async {
    final PharmacyRequestState current = state;
    if (current is! PharmacyRequestLoaded ||
        !current.request.hasPrescription ||
        current.prescription is PrescriptionLoading ||
        current.prescription is PrescriptionReady) {
      return;
    }
    emit(current.copyWith(prescription: const PrescriptionLoading()));
    final Either<Failure, Uint8List> result = await repository.getPrescription(
      requestId,
    );
    if (isClosed) return;
    final PharmacyRequestState latest = state;
    if (latest is! PharmacyRequestLoaded) return;
    emit(
      latest.copyWith(
        prescription: result.fold(
          PrescriptionFailed.new,
          (Uint8List bytes) => bytes.isEmpty
              ? const PrescriptionFailed(ServerFailure())
              : PrescriptionReady(bytes),
        ),
      ),
    );
  }

  Future<void> acceptQuote() => _answer(QuoteAnswer.accepting);

  Future<void> rejectQuote() => _answer(QuoteAnswer.rejecting);

  /// Only while the quote awaits the customer, one answer at a time. A
  /// refusal refetches, so the screen shows where the request really is.
  Future<void> _answer(QuoteAnswer answer) async {
    final PharmacyRequestState current = state;
    if (current is! PharmacyRequestLoaded ||
        current.isAnswering ||
        !current.request.awaitsCustomer) {
      return;
    }
    emit(current.copyWith(answer: answer));

    final Either<Failure, PharmacyRequestNotice> outcome =
        answer == QuoteAnswer.accepting
        ? (await repository.acceptQuote(requestId)).map(
            (PharmacyQuoteAcceptance a) => QuoteAccepted(++_seq, a.orderId),
          )
        : (await repository.rejectQuote(
            requestId,
          )).map((_) => QuoteRejected(++_seq));
    if (isClosed) return;
    final PharmacyRequestState latest = state;
    if (latest is! PharmacyRequestLoaded) return;

    await outcome.fold(
      (Failure failure) async {
        emit(
          latest.copyWith(
            answer: QuoteAnswer.none,
            notice: QuoteAnswerFailed(
              ++_seq,
              failure,
              notActionable: _isNotActionable(failure),
            ),
          ),
        );
        await refresh();
      },
      (PharmacyRequestNotice notice) async {
        emit(latest.copyWith(answer: QuoteAnswer.none, notice: notice));
        // The request moved on (accepted → ordered, or declined).
        await refresh();
      },
    );
  }

  static bool _isNotActionable(Failure failure) => switch (failure) {
    ServerFailure(:final code) ||
    ForbiddenFailure(:final code) ||
    ConflictFailure(:final code) => code == pharmacyQuoteNotActionableCode,
    _ => false,
  };

  @override
  Future<void> close() async {
    await _realtimeSub?.cancel();
    return super.close();
  }
}
