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
  final PrescriptionPreview prescription;

  /// One-shot feedback; any later state clears it.
  final RefreshFailed? notice;

  const PharmacyRequestLoaded({
    required this.request,
    this.prescription = const PrescriptionNotLoaded(),
    this.notice,
  });

  /// Every change clears [notice] unless a new one is passed.
  PharmacyRequestLoaded copyWith({
    PharmacyRequestDetails? request,
    PrescriptionPreview? prescription,
    RefreshFailed? notice,
  }) => PharmacyRequestLoaded(
    request: request ?? this.request,
    prescription: prescription ?? this.prescription,
    notice: notice,
  );

  @override
  List<Object?> get props => [request, prescription, notice];
}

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

/// A pull-to-refresh failed; what's shown stays. [seq] makes each one
/// distinct, so the same failure twice still fires the listener.
final class RefreshFailed extends Equatable {
  final int seq;
  final Failure failure;

  const RefreshFailed(this.seq, this.failure);

  @override
  List<Object?> get props => [seq, failure];
}
