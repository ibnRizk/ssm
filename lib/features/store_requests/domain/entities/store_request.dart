import 'package:equatable/equatable.dart';

import '../../../../core/location/geo_point.dart';
import '../../../../core/media/picked_photo.dart';

/// Why a store request can't be sent yet.
enum StoreRequestIssue { noDeliveryLocation, noContent }

/// A request for a store whose category takes requests (supermarket,
/// sweets, fruits & vegetables…) to price what the customer wants. It goes
/// to a one-time location; the recipient is the customer unless someone
/// else was named.
class StoreRequestDraft extends Equatable {
  final int storeId;

  /// Trimmed; null when the customer only attached photos.
  final String? requestText;
  final List<PickedPhoto> photos;
  final String deliveryAddress;
  final GeoPoint location;

  /// Null to let the server use the customer's own name and phone.
  final String? recipientName;

  /// E.164, e.g. `+966512345678`.
  final String? recipientPhone;
  final String? deliveryNote;

  const StoreRequestDraft({
    required this.storeId,
    required this.deliveryAddress,
    required this.location,
    this.requestText,
    this.photos = const <PickedPhoto>[],
    this.recipientName,
    this.recipientPhone,
    this.deliveryNote,
  });

  /// The backend's limits: 1–3 photos, each at most 10 MB; text ≤ 2000
  /// characters, note ≤ 500.
  static const int maxPhotos = 3;
  static const int maxPhotoBytes = 10 * 1024 * 1024;
  static const int maxTextLength = 2000;
  static const int maxNoteLength = 500;

  /// The backend needs a text, a photo, or both.
  static bool hasContent({
    required String? requestText,
    required List<PickedPhoto> photos,
  }) => (requestText?.trim().isNotEmpty ?? false) || photos.isNotEmpty;

  @override
  List<Object?> get props => [
    storeId,
    requestText,
    photos,
    deliveryAddress,
    location,
    recipientName,
    recipientPhone,
    deliveryNote,
  ];
}

/// The backend's answer to a sent request (HTTP 201).
class StoreRequestReceipt extends Equatable {
  final int id;

  /// The price disclaimer the backend sends back. Null if it sent none.
  final String? warning;

  const StoreRequestReceipt({required this.id, this.warning});

  @override
  List<Object?> get props => [id, warning];
}
