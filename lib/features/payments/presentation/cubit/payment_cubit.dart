import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/online_payment.dart';
import '../../domain/repos/payments_repository.dart';
import 'payment_state.dart';

/// One online payment, from asking for the link to the server's verdict.
/// Screen-scoped (provided at the payment route).
///
/// Only `GET payments/moyasar/{id}` decides whether it's paid: the page's
/// redirect merely says it's time to ask. A lost connection or a slow
/// gateway ends in [PaymentUnconfirmed], never in "failed".
class PaymentCubit extends Cubit<PaymentState> {
  final PaymentRequest request;
  final PaymentsRepository repository;

  /// The pause between status checks; swapped in tests.
  final Future<void> Function(Duration duration) wait;

  PaymentCubit({
    required this.request,
    required this.repository,
    this.wait = Future<void>.delayed,
  }) : super(const PaymentStarting());

  static const Duration checkInterval = Duration(seconds: 3);

  /// About half a minute of asking before giving the customer a choice.
  static const int maxChecks = 10;

  bool _starting = false;

  /// The last link, to look up if the server then says "not payable".
  OnlinePayment? _payment;

  /// Gets the link — first, after a failure to, or after a failed payment.
  Future<void> start() async {
    final bool allowed = switch (state) {
      PaymentStarting() => true,
      final PaymentStartFailed failed => failed.canRetry,
      PaymentFailed() => request.subject.canRetryAfterFailure,
      _ => false,
    };
    if (_starting || !allowed) return;
    _starting = true;
    emit(const PaymentStarting());
    final Either<Failure, OnlinePayment> result = await repository
        .createPayment(request);
    _starting = false;
    if (isClosed) return;
    await result.fold(
      (Failure failure) async {
        final PaymentStartFailed failed = PaymentStartFailed(failure);
        // Nothing left to pay: the earlier link may have gone through.
        if (_payment case final OnlinePayment earlier when failed.isNotPayable) {
          return _verify(earlier, checks: 1);
        }
        emit(failed);
      },
      (OnlinePayment payment) async {
        _payment = payment;
        emit(switch (payment) {
          OnlinePayment(status: PaymentStatus.paid) => PaymentPaid(payment),
          OnlinePayment(url: null) => const PaymentStartFailed(ServerFailure()),
          _ => PaymentOpen(payment),
        });
      },
    );
  }

  /// Moyasar sent the customer back.
  Future<void> onReturned() async {
    if (state case PaymentOpen(:final OnlinePayment payment)) {
      await _verify(payment, checks: maxChecks);
    }
  }

  /// A quiet look while the page is still up — the app came back from the
  /// bank's app, or the page failed to load: the redirect may never come.
  /// Pending, or no answer, leaves the page as it is. "Failed" closes it:
  /// the server is done with this payment (and has cancelled an order), so
  /// paying on this page now would be paying for nothing.
  Future<void> checkWhileOpen() async {
    final PaymentState before = state;
    if (before is! PaymentOpen) return;
    final Either<Failure, OnlinePayment> result = await repository.getPayment(
      before.payment.id,
    );
    if (isClosed || state != before) return;
    result.fold((_) {}, (OnlinePayment payment) {
      switch (payment.status) {
        case PaymentStatus.paid:
          emit(PaymentPaid(payment));
        case PaymentStatus.failed:
          emit(PaymentFailed(payment));
        case PaymentStatus.pending:
          break;
      }
    });
  }

  /// The customer closes the page. It's asked about first: they may have
  /// paid and closed it before the redirect.
  Future<void> leave() async {
    if (state case PaymentOpen(:final OnlinePayment payment)) {
      await _verify(payment, checks: 1, leaving: true);
    }
  }

  /// From [PaymentUnconfirmed].
  Future<void> checkAgain() async {
    if (state case PaymentUnconfirmed(:final OnlinePayment payment)) {
      await _verify(payment, checks: maxChecks);
    }
  }

  Future<void> _verify(
    OnlinePayment payment, {
    required int checks,
    bool leaving = false,
  }) async {
    emit(PaymentVerifying(payment));
    bool answered = false;
    for (int i = 0; i < checks; i++) {
      if (i > 0) await wait(checkInterval);
      if (isClosed) return;
      final Either<Failure, OnlinePayment> result = await repository.getPayment(
        payment.id,
      );
      if (isClosed) return;
      final OnlinePayment? fresh = result.fold((_) => null, (p) => p);
      answered = fresh != null;
      switch (fresh?.status) {
        case PaymentStatus.paid:
          return emit(PaymentPaid(fresh!));
        case PaymentStatus.failed:
          return emit(PaymentFailed(fresh!));
        case PaymentStatus.pending || null:
          break;
      }
    }
    emit(
      leaving && answered ? const PaymentLeft() : PaymentUnconfirmed(payment),
    );
  }
}
