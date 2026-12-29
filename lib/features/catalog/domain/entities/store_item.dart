import 'package:equatable/equatable.dart';

import 'item_offer.dart';

export 'item_offer.dart';

enum DiscountType { percent, amount }

/// A product a store sells.
class StoreItem extends Equatable {
  final int id;
  final String name;
  final String? description;
  final String? imageUrl;

  /// List price, before [discount].
  final double price;
  final double discount;
  final DiscountType discountType;
  final int? storeId;

  /// The offer running when the product was fetched; null without one.
  final ItemOffer? offer;

  const StoreItem({
    required this.id,
    required this.name,
    required this.price,
    this.description,
    this.imageUrl,
    this.discount = 0,
    this.discountType = DiscountType.amount,
    this.storeId,
    this.offer,
  });

  /// The price with [discount] taken off. Never negative, whatever the
  /// merchant typed. Show and charge [priceAt], which knows about [offer].
  double get finalPrice {
    final double off = switch (discountType) {
      DiscountType.percent => price * discount / 100,
      DiscountType.amount => discount,
    };
    final double result = price - off;
    return result < 0 ? 0 : result;
  }

  /// What one unit costs at [now]: the offer's own price while it runs, the
  /// full price once it ends, or the plain discount when there's no offer.
  double priceAt(DateTime now) {
    final ItemOffer? offer = this.offer;
    if (offer == null) return finalPrice;
    return offer.isRunningAt(now) ? offer.priceAfter : offer.priceBefore;
  }

  /// The price to strike through at [now]; null when nothing is off.
  double? priceBeforeAt(DateTime now) {
    final double before = offer?.priceBefore ?? price;
    return priceAt(now) < before ? before : null;
  }

  @override
  List<Object?> get props => [
    id,
    name,
    description,
    imageUrl,
    price,
    discount,
    discountType,
    storeId,
    offer,
  ];
}
