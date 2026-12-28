import '../../../../core/api/json_readers.dart';
import '../../../../core/error/exceptions.dart';
import '../../../catalog/data/models/store_model.dart';
import '../../domain/entities/store_promotion.dart';

/// A promotion as returned by `GET /stores/featured-promotions`.
///
/// `store_path`, `store_url` and the desktop banner are ignored on purpose:
/// the app opens the store by id, never a link from the response.
class PromotionModel extends StorePromotion {
  const PromotionModel({
    required super.id,
    required super.storeId,
    super.storeName,
    super.bannerUrl,
    super.videoUrl,
    super.orderingMode,
    super.isPharmacy,
  });

  const PromotionModel.ssmBanner({required super.id, required super.bannerUrl})
    : super.ssmBanner();

  /// The `type` of SSM's own banner. Any other, or none (an older backend),
  /// is a store's.
  static const String _ssmBannerType = 'ssm_banner';

  /// Null for a store entry that can't be opened (no id, no store) or has
  /// nothing to show (no banner and no store name), and for an SSM banner
  /// without its image.
  static PromotionModel? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final int? id = jsonInt(json['id']);
    final String? bannerUrl = jsonHttpUrl(json['mobile_banner_url']);
    if (jsonString(json['type']) == _ssmBannerType) {
      if (id == null || bannerUrl == null) return null;
      return PromotionModel.ssmBanner(id: id, bannerUrl: bannerUrl);
    }
    final dynamic store = json['store'];
    final int? storeId =
        jsonInt(json['store_id']) ??
        (store is Map ? jsonInt(store['id']) : null);
    final String? storeName = store is Map ? jsonString(store['name']) : null;
    if (id == null || storeId == null) return null;
    if (bannerUrl == null && storeName == null) return null;
    return PromotionModel(
      id: id,
      storeId: storeId,
      storeName: storeName,
      bannerUrl: bannerUrl,
      videoUrl: jsonHttpUrl(json['video_url']),
      // On the nested store; the promotion itself as a fallback.
      orderingMode: StoreModel.orderingModeFromJson(
        (store is Map ? store['ordering_mode'] : null) ?? json['ordering_mode'],
      ),
      isPharmacy:
          jsonBool(store is Map ? store['is_pharmacy'] : null) ??
          jsonBool(json['is_pharmacy']) ??
          false,
    );
  }

  /// `{ "total_size", "limit", "offset", "promotions": [...] }`, skipping
  /// unusable entries. Throws [ServerException] without a `promotions` list.
  static List<PromotionModel> listFromJson(dynamic json) {
    final dynamic promotions = json is Map ? json['promotions'] : null;
    if (promotions is! List) throw const ServerException();
    return promotions
        .map(PromotionModel.tryFromJson)
        .whereType<PromotionModel>()
        .toList(growable: false);
  }
}
