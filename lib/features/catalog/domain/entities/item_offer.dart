import 'package:equatable/equatable.dart';

import 'store_item.dart';

/// A merchant's time-boxed offer on a product. The server only sends one
/// that's running right now, with both prices worked out.
class ItemOffer extends Equatable {
  final double discount;
  final DiscountType discountType;
  final double priceBefore;
  final double priceAfter;

  /// Null for an offer with no end date.
  final DateTime? endsAt;

  const ItemOffer({
    required this.discount,
    required this.discountType,
    required this.priceBefore,
    required this.priceAfter,
    this.endsAt,
  });

  /// Whether it's still on at [now] — it may end while the product is on
  /// screen. Its start isn't checked: the server already did.
  bool isRunningAt(DateTime now) => endsAt == null || now.isBefore(endsAt!);

  @override
  List<Object?> get props => [
    discount,
    discountType,
    priceBefore,
    priceAfter,
    endsAt,
  ];
}
