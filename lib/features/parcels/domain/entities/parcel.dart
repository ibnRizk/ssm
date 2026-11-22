import 'package:equatable/equatable.dart';

import '../../../../core/location/geo_point.dart';
import '../../../../core/utils/localized_text.dart';

/// Where a warehouse parcel is — see `ParcelModel.statusFromWire` for the
/// wire values (`ARRIVED_AT_WAREHOUSE`, `OUT_FOR_DELIVERY`,
/// `FAILED_DELIVERY`, `RETURNED_TO_WAREHOUSE`, `DELIVERED`).
///
/// Not linear: a failed delivery is retried or returned to the warehouse,
/// and a returned parcel is assigned again. The local fallback timeline
/// maps each status explicitly (`ParcelLabels.timeline`) rather than
/// comparing positions.
enum ParcelStatus {
  /// Created by an admin, not yet received at the warehouse.
  processing,
  atWarehouse,
  outForDelivery,

  /// The driver tried and couldn't deliver; they retry or bring it back.
  failedDelivery,

  /// Back at the warehouse with no driver, waiting to be assigned again.
  returnedToWarehouse,
  delivered,
}

/// One row of the server's ready-to-draw `tracking_steps` (parcel
/// details only). [status] is the raw wire value, so a failed-delivery or
/// returned step can be told apart.
class ParcelTrackingStep extends Equatable {
  final String? status;
  final LocalizedText label;
  final bool done;
  final bool current;

  /// When the step was reached, if it was.
  final DateTime? at;

  const ParcelTrackingStep({
    required this.label,
    required this.done,
    required this.current,
    this.status,
    this.at,
  });

  /// A failed attempt or a return — drawn as an alert.
  bool get isSetback => switch (status?.toLowerCase()) {
    'failed_delivery' || 'returned_to_warehouse' => true,
    _ => false,
  };

  @override
  List<Object?> get props => [status, label, done, current, at];
}

enum ParcelPaymentType {
  prepaid,

  /// Cash on delivery — [Parcel.codAmount] is due to the driver.
  cod,
}

/// A parcel an admin registered at the SSM warehouse, delivered by an SSM
/// driver. Belongs to the customer by id or recipient phone.
class Parcel extends Equatable {
  final int id;

  /// Shown to the customer, e.g. `SSM-P2048`. Falls back to the id.
  final String reference;
  final ParcelStatus status;
  final ParcelPaymentType paymentType;

  /// Zero for prepaid parcels.
  final double codAmount;

  /// What the customer pays for delivery — always 0 per the API guide.
  final double deliveryFee;
  final String currency;

  /// The drop-off the customer sent, if any.
  final GeoPoint? dropoffLocation;
  final String? deliveryAddress;
  final DateTime? updatedAt;

  /// The server's own wording of [status], when it sent one.
  final LocalizedText? statusLabel;

  /// The server's ready-to-draw timeline (parcel details only); empty
  /// when it sent none — the app then draws its own from [status].
  final List<ParcelTrackingStep> trackingSteps;

  const Parcel({
    required this.id,
    required this.reference,
    required this.status,
    required this.paymentType,
    required this.codAmount,
    required this.deliveryFee,
    required this.currency,
    this.dropoffLocation,
    this.deliveryAddress,
    this.updatedAt,
    this.statusLabel,
    this.trackingSteps = const <ParcelTrackingStep>[],
  });

  bool get hasDropoffLocation => dropoffLocation != null;

  /// The courier is on the way and completes the delivery with the
  /// customer's delivery code.
  bool get needsDeliveryOtp => status == ParcelStatus.outForDelivery;

  /// The backend refuses a drop-off once the parcel is delivered.
  bool get acceptsDropoffLocation => status != ParcelStatus.delivered;

  /// The app offers the drop-off action while the parcel sits at the
  /// warehouse — first arrival, or back after a failed delivery (a wrong
  /// location is a common reason). Before that there's nothing to deliver
  /// yet, and once out for delivery the driver already left.
  bool get offersDropoffAction =>
      status == ParcelStatus.atWarehouse ||
      status == ParcelStatus.returnedToWarehouse;

  /// Waiting on the customer: at the warehouse, no drop-off sent yet.
  bool get awaitsDropoffLocation =>
      status == ParcelStatus.atWarehouse && !hasDropoffLocation;

  /// The parcel the "send my location" card acts on: the first (newest, in
  /// API order) parcel at the warehouse still waiting for a drop-off, else
  /// the first one at the warehouse — so the customer can correct a
  /// location already sent. Null when none is at the warehouse.
  static Parcel? dropoffTarget(List<Parcel> parcels) {
    Parcel? atWarehouse;
    for (final Parcel parcel in parcels) {
      if (parcel.awaitsDropoffLocation) return parcel;
      if (parcel.status == ParcelStatus.atWarehouse) {
        atWarehouse ??= parcel;
      }
    }
    return atWarehouse;
  }

  @override
  List<Object?> get props => [
    id,
    reference,
    status,
    paymentType,
    codAmount,
    deliveryFee,
    currency,
    dropoffLocation,
    deliveryAddress,
    updatedAt,
    statusLabel,
    trackingSteps,
  ];
}

/// What the customer sends for a parcel's delivery.
class ParcelDropoff extends Equatable {
  final GeoPoint location;

  /// Street, building, gate — free text for the driver.
  final String deliveryAddress;
  final String? notes;

  const ParcelDropoff({
    required this.location,
    required this.deliveryAddress,
    this.notes,
  });

  @override
  List<Object?> get props => [location, deliveryAddress, notes];
}
