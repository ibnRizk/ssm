import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/order_quote.dart';

/// `{ subtotal, tax, discounts { coupon, delivery, product, first_order },
/// original_delivery_charge, delivery_charge, free_delivery_applied,
/// free_delivery_source, total, currency, minimum_order,
/// below_minimum_order, unavailable_cart_ids }`, at the top level.
class OrderQuoteModel extends OrderQuote {
  const OrderQuoteModel({
    required super.subtotal,
    required super.deliveryCharge,
    required super.total,
    required super.currency,
    super.tax,
    super.couponDiscount,
    super.originalDeliveryCharge,
    super.freeDelivery,
    super.freeDeliverySource,
    super.productDiscount,
    super.firstOrderDiscount,
    super.minimumOrder,
    super.belowMinimumOrder,
    super.unavailableCartIds,
  });

  /// Throws [ServerException] without the amounts the checkout shows — a
  /// partial quote must never pass for the total.
  factory OrderQuoteModel.fromJson(dynamic json) {
    if (json is! Map) throw const ServerException();
    final double? subtotal = jsonDouble(json['subtotal']);
    final double? deliveryCharge = jsonDouble(json['delivery_charge']);
    final double? total = jsonDouble(json['total']);
    if (subtotal == null || deliveryCharge == null || total == null) {
      throw const ServerException();
    }
    final dynamic discounts = json['discounts'];
    final bool freeDelivery = jsonBool(json['free_delivery_applied']) ?? false;
    return OrderQuoteModel(
      subtotal: subtotal,
      deliveryCharge: deliveryCharge,
      total: total,
      currency: jsonString(json['currency']) ?? 'SAR',
      tax: jsonDouble(json['tax']) ?? 0,
      couponDiscount: discounts is Map
          ? jsonDouble(discounts['coupon']) ?? 0
          : 0,
      originalDeliveryCharge: jsonDouble(json['original_delivery_charge']),
      freeDelivery: freeDelivery,
      freeDeliverySource: freeDelivery
          ? _source(json['free_delivery_source'])
          : null,
      productDiscount: discounts is Map
          ? jsonDouble(discounts['product']) ?? 0
          : 0,
      firstOrderDiscount: discounts is Map
          ? jsonDouble(discounts['first_order']) ?? 0
          : 0,
      minimumOrder: jsonDouble(json['minimum_order']) ?? 0,
      belowMinimumOrder: jsonBool(json['below_minimum_order']) ?? false,
      unavailableCartIds: _ids(json['unavailable_cart_ids']),
    );
  }

  static List<int> _ids(dynamic value) => value is List
      ? value.map(jsonInt).whereType<int>().toList(growable: false)
      : const <int>[];

  static FreeDeliverySource? _source(dynamic value) =>
      switch (jsonString(value)?.toLowerCase()) {
        'coupon' => FreeDeliverySource.coupon,
        'subscription' => FreeDeliverySource.subscription,
        'loyalty' => FreeDeliverySource.loyalty,
        _ => null,
      };
}
