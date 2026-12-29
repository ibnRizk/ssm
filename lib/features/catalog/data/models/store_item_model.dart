import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/catalog_page.dart';
import '../../domain/entities/store_item.dart';

/// One product of `GET /items/latest`.
class StoreItemModel extends StoreItem {
  const StoreItemModel({
    required super.id,
    required super.name,
    required super.price,
    super.description,
    super.imageUrl,
    super.discount,
    super.discountType,
    super.storeId,
    super.offer,
  });

  /// Null for an entry without an id, name or price — it can't be sold.
  static StoreItemModel? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final int? id = jsonInt(json['id']);
    final String? name = jsonString(json['name']);
    final double? price = jsonDouble(json['price']);
    if (id == null || name == null || price == null) return null;
    return StoreItemModel(
      id: id,
      name: name,
      price: price,
      description: jsonString(json['description']),
      imageUrl:
          jsonHttpUrl(json['image_full_url']) ?? jsonHttpUrl(json['image']),
      discount: jsonDouble(json['discount']) ?? 0,
      discountType: _discountType(json['discount_type']),
      storeId: jsonInt(json['store_id']),
      offer: _offerFromJson(json['offer']),
    );
  }

  static DiscountType _discountType(dynamic value) =>
      jsonString(value) == 'percent'
      ? DiscountType.percent
      : DiscountType.amount;

  /// `{ discount, discount_type, price_before_discount,
  /// price_after_discount, starts_at, ends_at, status }`, sent only while
  /// the offer runs. Null for one that isn't active, or doesn't lower the
  /// price.
  static ItemOffer? _offerFromJson(dynamic json) {
    if (json is! Map) return null;
    final String status = jsonString(json['status']) ?? 'active';
    final double? before = jsonDouble(json['price_before_discount']);
    final double? after = jsonDouble(json['price_after_discount']);
    if (status != 'active' || before == null || after == null) return null;
    if (after < 0 || after >= before) return null;
    return ItemOffer(
      discount: jsonDouble(json['discount']) ?? 0,
      discountType: _discountType(json['discount_type']),
      priceBefore: before,
      priceAfter: after,
      endsAt: DateTime.tryParse(jsonString(json['ends_at']) ?? '')?.toLocal(),
    );
  }

  /// `{ "total_size", "limit", "offset", "products": [...] }`. Throws
  /// [ServerException] without a `products` list.
  static CatalogPage<StoreItem> pageFromJson(dynamic json) {
    final dynamic products = json is Map ? json['products'] : null;
    if (products is! List) throw const ServerException();
    final List<StoreItemModel> items = products
        .map(StoreItemModel.tryFromJson)
        .whereType<StoreItemModel>()
        .toList(growable: false);
    return CatalogPage<StoreItem>(
      items: items,
      totalSize: jsonInt((json as Map)['total_size']) ?? items.length,
    );
  }
}
