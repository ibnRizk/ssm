import 'package:equatable/equatable.dart';

import '../../../../core/delivery/delivery_point_status.dart';
import '../../../../core/error/failures.dart';
import '../../../catalog/domain/entities/store.dart';
import '../../domain/entities/pharmacy_request.dart';
import '../../domain/entities/prescription_image.dart';

/// The pharmacy request form. Not a state union: the form stays on screen
/// through picking, submitting and failures, so those are fields of it.
class PharmacyOrderState extends Equatable {
  final PharmacyOptions options;

  /// Picked from the list; null for any other — then the name the customer
  /// typed, if any, goes with the request.
  final Store? pharmacy;

  /// Where the medicine goes — a fresh GPS fix or map pin.
  final DeliveryPointStatus delivery;

  /// Someone else receives it; null for the customer.
  final DeliveryRecipient? recipient;
  final PrescriptionImage? prescription;

  /// The camera or gallery is open.
  final bool picking;
  final bool submitting;

  /// Set once the backend accepted the request (HTTP 201).
  final PharmacyRequestReceipt? receipt;

  /// One-shot feedback; any later state clears it.
  final PharmacyNotice? notice;

  const PharmacyOrderState({
    this.options = const PharmacyOptionsLoading(),
    this.pharmacy,
    this.delivery = const DeliveryPointNone(),
    this.recipient,
    this.prescription,
    this.picking = false,
    this.submitting = false,
    this.receipt,
    this.notice,
  });

  /// [pharmacy] and [recipient] take a function, so null can clear them.
  /// [notice] is dropped unless a new one is passed.
  PharmacyOrderState copyWith({
    PharmacyOptions? options,
    Store? Function()? pharmacy,
    DeliveryPointStatus? delivery,
    DeliveryRecipient? Function()? recipient,
    PrescriptionImage? prescription,
    bool clearPrescription = false,
    bool? picking,
    bool? submitting,
    PharmacyRequestReceipt? receipt,
    PharmacyNotice? notice,
  }) => PharmacyOrderState(
    options: options ?? this.options,
    pharmacy: pharmacy == null ? this.pharmacy : pharmacy(),
    delivery: delivery ?? this.delivery,
    recipient: recipient == null ? this.recipient : recipient(),
    prescription: clearPrescription ? null : prescription ?? this.prescription,
    picking: picking ?? this.picking,
    submitting: submitting ?? this.submitting,
    receipt: receipt ?? this.receipt,
    notice: notice,
  );

  @override
  List<Object?> get props => [
    options,
    pharmacy,
    delivery,
    recipient,
    prescription,
    picking,
    submitting,
    receipt,
    notice,
  ];
}

// --- What the customer can choose from ---

sealed class PharmacyOptions extends Equatable {
  const PharmacyOptions();

  @override
  List<Object?> get props => [];
}

final class PharmacyOptionsLoading extends PharmacyOptions {
  const PharmacyOptionsLoading();
}

final class PharmacyOptionsLoaded extends PharmacyOptions {
  final List<Store> pharmacies;

  const PharmacyOptionsLoaded({required this.pharmacies});

  @override
  List<Object?> get props => [pharmacies];
}

final class PharmacyOptionsError extends PharmacyOptions {
  final Failure failure;

  const PharmacyOptionsError(this.failure);

  @override
  List<Object?> get props => [failure];
}

// --- One-shot feedback ---

/// [seq] makes each notice distinct, so the same problem twice in a row is
/// still shown twice.
sealed class PharmacyNotice extends Equatable {
  final int seq;

  const PharmacyNotice(this.seq);

  @override
  List<Object?> get props => [seq];
}

/// The form isn't complete yet.
final class PharmacyIncomplete extends PharmacyNotice {
  final PharmacyRequestIssue issue;

  const PharmacyIncomplete(super.seq, this.issue);

  @override
  List<Object?> get props => [seq, issue];
}

/// The picked image wasn't attached — the backend would refuse it.
final class PrescriptionRejected extends PharmacyNotice {
  final PrescriptionImageIssue issue;

  const PrescriptionRejected(super.seq, this.issue);

  @override
  List<Object?> get props => [seq, issue];
}

/// Picking or sending failed.
final class PharmacyActionFailed extends PharmacyNotice {
  final Failure failure;

  const PharmacyActionFailed(super.seq, this.failure);

  @override
  List<Object?> get props => [seq, failure];
}
