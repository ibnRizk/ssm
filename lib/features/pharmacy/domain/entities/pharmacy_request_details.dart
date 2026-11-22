import 'package:equatable/equatable.dart';

import '../../../../core/utils/localized_text.dart';

/// Where a pharmacy request stands. Read leniently from the backend's
/// `status` — see `PharmacyRequestDetailsModel.statusFromWire`.
enum PharmacyRequestStatus {
  /// Sent; the pharmacy hasn't priced it yet.
  pending,

  /// Priced — waiting for the customer to accept or reject the quote.
  quoted,

  /// The customer accepted; an order now carries it.
  accepted,

  /// The pharmacy declined the request.
  rejected,

  /// The customer turned the quote down.
  declined,

  /// Cancelled or expired.
  cancelled,
}

/// `GET /customer/pharmacy-requests/{id}`.
class PharmacyRequestDetails extends Equatable {
  final int id;
  final PharmacyRequestStatus status;

  /// The server's own wording of [status], when it sent one.
  final LocalizedText? statusLabel;
  final String? pharmacyName;
  final String? requestText;

  /// What the pharmacy will deliver, e.g. "Panadol ×2".
  final String? medicineSummary;
  final String? pharmacyNote;

  /// Why the pharmacy declined, when it said.
  final String? rejectionReason;
  final double? medicineAmount;
  final double? deliveryFee;

  /// Medicine + delivery — the exact amount the order is created with.
  final double? totalAmount;
  final String currency;
  final bool hasPrescription;

  /// Set once the quote was accepted.
  final int? orderId;
  final DateTime? createdAt;

  const PharmacyRequestDetails({
    required this.id,
    required this.status,
    this.statusLabel,
    this.pharmacyName,
    this.requestText,
    this.medicineSummary,
    this.pharmacyNote,
    this.rejectionReason,
    this.medicineAmount,
    this.deliveryFee,
    this.totalAmount,
    this.currency = 'SAR',
    this.hasPrescription = false,
    this.orderId,
    this.createdAt,
  });

  /// The quote is the customer's to accept or reject.
  bool get awaitsCustomer =>
      status == PharmacyRequestStatus.quoted && orderId == null;

  /// The server's total; else medicine + delivery when both are known.
  double? get total =>
      totalAmount ??
      (medicineAmount != null && deliveryFee != null
          ? medicineAmount! + deliveryFee!
          : null);

  bool get isFinal => switch (status) {
    PharmacyRequestStatus.pending || PharmacyRequestStatus.quoted => false,
    _ => true,
  };

  @override
  List<Object?> get props => [
    id,
    status,
    statusLabel,
    pharmacyName,
    requestText,
    medicineSummary,
    pharmacyNote,
    rejectionReason,
    medicineAmount,
    deliveryFee,
    totalAmount,
    currency,
    hasPrescription,
    orderId,
    createdAt,
  ];
}

/// The order an accepted quote became.
class PharmacyQuoteAcceptance extends Equatable {
  final int orderId;
  final double? total;

  const PharmacyQuoteAcceptance({required this.orderId, this.total});

  @override
  List<Object?> get props => [orderId, total];
}
