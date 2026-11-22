import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/pharmacy_request_details.dart';

sealed class PharmacyRequestState extends Equatable {
  const PharmacyRequestState();

  @override
  List<Object?> get props => [];
}

final class PharmacyRequestLoading extends PharmacyRequestState {
  const PharmacyRequestLoading();
}

/// The first load failed.
final class PharmacyRequestError extends PharmacyRequestState {
  final Failure failure;

  const PharmacyRequestError(this.failure);

  @override
  List<Object?> get props => [failure];
}

final class PharmacyRequestLoaded extends PharmacyRequestState {
  final PharmacyRequestDetails request;
  final QuoteAnswer answer;
  final PrescriptionPreview prescription;

  /// One-shot feedback; see [PharmacyRequestNotice].
  final PharmacyRequestNotice? notice;

  const PharmacyRequestLoaded({
    required this.request,
    this.answer = QuoteAnswer.none,
    this.prescription = const PrescriptionNotLoaded(),
    this.notice,
  });

  /// Every change clears [notice] unless a new one is passed.
  PharmacyRequestLoaded copyWith({
    PharmacyRequestDetails? request,
    QuoteAnswer? answer,
    PrescriptionPreview? prescription,
    PharmacyRequestNotice? notice,
  }) => PharmacyRequestLoaded(
    request: request ?? this.request,
    answer: answer ?? this.answer,
    prescription: prescription ?? this.prescription,
    notice: notice,
  );

  bool get isAnswering => answer != QuoteAnswer.none;

  @override
  List<Object?> get props => [request, answer, prescription, notice];
}

/// The customer's answer to the quote while it's on its way.
enum QuoteAnswer { none, accepting, rejecting }

sealed class PrescriptionPreview extends Equatable {
  const PrescriptionPreview();

  @override
  List<Object?> get props => [];
}

final class PrescriptionNotLoaded extends PrescriptionPreview {
  const PrescriptionNotLoaded();
}

final class PrescriptionLoading extends PrescriptionPreview {
  const PrescriptionLoading();
}

final class PrescriptionReady extends PrescriptionPreview {
  final Uint8List bytes;

  const PrescriptionReady(this.bytes);

  /// By identity — comparing an image byte by byte on every emit is waste.
  @override
  List<Object?> get props => [identityHashCode(bytes)];
}

final class PrescriptionFailed extends PrescriptionPreview {
  final Failure failure;

  const PrescriptionFailed(this.failure);

  @override
  List<Object?> get props => [failure];
}

/// [seq] makes each notice distinct, so the same one twice still fires
/// the listener.
sealed class PharmacyRequestNotice extends Equatable {
  final int seq;

  const PharmacyRequestNotice(this.seq);

  @override
  List<Object?> get props => [seq];
}

/// The quote became order [orderId] — the screen opens its tracking.
final class QuoteAccepted extends PharmacyRequestNotice {
  final int orderId;

  const QuoteAccepted(super.seq, this.orderId);

  @override
  List<Object?> get props => [seq, orderId];
}

final class QuoteRejected extends PharmacyRequestNotice {
  const QuoteRejected(super.seq);
}

/// The answer wasn't taken. [notActionable]: the quote changed or was
/// already answered (422 `pharmacy_quote_not_actionable`) — the request was
/// refetched.
final class QuoteAnswerFailed extends PharmacyRequestNotice {
  final Failure failure;
  final bool notActionable;

  const QuoteAnswerFailed(
    super.seq,
    this.failure, {
    required this.notActionable,
  });

  @override
  List<Object?> get props => [seq, failure, notActionable];
}

/// A pull-to-refresh failed; what's shown stays.
final class RefreshFailed extends PharmacyRequestNotice {
  final Failure failure;

  const RefreshFailed(super.seq, this.failure);

  @override
  List<Object?> get props => [seq, failure];
}
