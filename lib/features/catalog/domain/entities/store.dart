import 'package:equatable/equatable.dart';

import '../../../../core/location/geo_point.dart';
import 'catalog_category.dart';

/// A store (restaurant, pharmacy, …) in the customer's zone.
class Store extends Equatable {
  final int id;
  final String name;
  final String? logoUrl;
  final String? coverUrl;
  final String? address;

  /// 0 when the store has no ratings yet — see [hasRating].
  final double rating;
  final int ratingCount;

  /// The store type it's listed under — a [CatalogCategory] id.
  final int? storeCategoryId;

  /// Free text as the merchant entered it, e.g. `30-40 min`.
  final String? deliveryTime;

  /// The fastest delivery, in minutes. Null when unknown.
  final int? minDeliveryTime;

  /// From the customer's location, in km, when the backend computed it.
  final double? distance;

  /// The lowest delivery charge; the real fee depends on distance and is
  /// computed at checkout. Null when unknown.
  final double? minimumDeliveryFee;
  final bool freeDelivery;
  final double? minimumOrder;

  /// Null when the backend doesn't say — no open/closed badge is shown then.
  final bool? isOpen;

  /// Cuisine or category names, for the subtitle line.
  final List<String> tags;

  /// Where orders are picked up — checkout quotes the delivery fee from the
  /// distance to it. Null when the backend has no pin.
  final GeoPoint? location;

  /// `ordering_mode`, set by the admin; null when the payload doesn't say
  /// — see [takesRequests].
  final CategoryOrderingMode? orderingMode;

  /// `is_pharmacy`: its requests carry a prescription and go through the
  /// pharmacy request flow instead of the general store request.
  final bool isPharmacy;

  const Store({
    required this.id,
    required this.name,
    this.logoUrl,
    this.coverUrl,
    this.address,
    this.storeCategoryId,
    this.rating = 0,
    this.ratingCount = 0,
    this.deliveryTime,
    this.minDeliveryTime,
    this.distance,
    this.minimumDeliveryFee,
    this.freeDelivery = false,
    this.minimumOrder,
    this.isOpen,
    this.tags = const <String>[],
    this.location,
    this.orderingMode,
    this.isPharmacy = false,
  });

  bool get hasRating => ratingCount > 0 && rating > 0;

  /// Whether the store is ordered from by request (text / photos priced by
  /// the merchant) rather than its catalog. The store's own
  /// [orderingMode] decides; [categoryTakesRequests] — the listing
  /// category's mode — only stands in when the payload didn't send one.
  bool takesRequests({bool categoryTakesRequests = false}) =>
      switch (orderingMode) {
        null => categoryTakesRequests,
        final CategoryOrderingMode mode => mode == CategoryOrderingMode.request,
      };

  @override
  List<Object?> get props => [
    id,
    name,
    logoUrl,
    coverUrl,
    address,
    storeCategoryId,
    rating,
    ratingCount,
    deliveryTime,
    minDeliveryTime,
    distance,
    minimumDeliveryFee,
    freeDelivery,
    minimumOrder,
    isOpen,
    tags,
    location,
    orderingMode,
    isPharmacy,
  ];
}
