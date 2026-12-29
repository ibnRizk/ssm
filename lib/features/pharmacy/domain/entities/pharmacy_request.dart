import 'package:equatable/equatable.dart';

import '../../../../core/location/geo_point.dart';
import 'prescription_image.dart';

/// Why a pharmacy request can't be sent yet.
enum PharmacyRequestIssue { noDeliveryLocation, noContent }

/// What the customer needs from a pharmacy. The server turns it into an
/// order right away and offers it to the courier nearest [location], who
/// buys it — there's no quote to wait for. The recipient is the customer
/// unless someone else was named.
class PharmacyRequestDraft extends Equatable {
  /// The longest [requestText] the server takes.
  static const int maxTextLength = 2000;

  /// A pharmacy picked from the list; null for any other.
  final int? pharmacyStoreId;

  /// The pharmacy as the customer wrote it. Null lets the courier go to the
  /// nearest one.
  final String? pharmacyName;

  /// Trimmed; null when the customer only attached a prescription.
  final String? requestText;
  final PrescriptionImage? prescription;

  /// Null to let the server use the customer's own name and phone.
  final String? recipientName;

  /// E.164, e.g. `+966512345678`.
  final String? recipientPhone;
  final String deliveryAddress;

  /// Required by the server, like [deliveryAddress].
  final GeoPoint location;

  const PharmacyRequestDraft({
    required this.deliveryAddress,
    required this.location,
    this.pharmacyStoreId,
    this.pharmacyName,
    this.recipientName,
    this.recipientPhone,
    this.requestText,
    this.prescription,
  });

  /// The backend needs a text, an image, or both.
  static bool hasContent({
    required String? requestText,
    required PrescriptionImage? prescription,
  }) => (requestText?.trim().isNotEmpty ?? false) || prescription != null;

  @override
  List<Object?> get props => [
    pharmacyStoreId,
    pharmacyName,
    requestText,
    prescription,
    recipientName,
    recipientPhone,
    deliveryAddress,
    location,
  ];
}

/// The backend's answer to a sent request (HTTP 201).
class PharmacyRequestReceipt extends Equatable {
  final int id;

  /// The order it became, to track. Null only if the server hasn't turned
  /// it into one yet.
  final int? orderId;

  const PharmacyRequestReceipt({required this.id, this.orderId});

  @override
  List<Object?> get props => [id, orderId];
}
