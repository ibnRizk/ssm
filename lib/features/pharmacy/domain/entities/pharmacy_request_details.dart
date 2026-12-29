import 'package:equatable/equatable.dart';

import '../../../../core/utils/localized_text.dart';

/// Where a pharmacy request stands. Read leniently from the backend's
/// `status` — see `PharmacyRequestDetailsModel.statusFromWire`.
enum PharmacyRequestStatus {
  /// Sent, but not an order yet.
  pending,

  /// An order now carries it.
  accepted,

  /// The pharmacy declined the request.
  rejected,

  /// The customer turned the pharmacy's price down (older requests).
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

  /// What the pharmacy priced, e.g. "Panadol ×2". This, [pharmacyNote] and
  /// [medicineAmount] are only on requests from before couriers bought the
  /// medicine themselves.
  final String? medicineSummary;
  final String? pharmacyNote;

  /// Why the pharmacy declined, when it said.
  final String? rejectionReason;
  final double? medicineAmount;
  final double? deliveryFee;

  /// The exact amount the order is created with — the delivery fee alone
  /// when there's no [medicineAmount].
  final double? totalAmount;
  final String currency;
  final bool hasPrescription;

  /// The order to track.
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

  /// The server's total; else medicine + delivery when both are known.
  double? get total =>
      totalAmount ??
      (medicineAmount != null && deliveryFee != null
          ? medicineAmount! + deliveryFee!
          : null);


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

