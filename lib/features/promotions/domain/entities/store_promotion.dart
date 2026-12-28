import 'package:equatable/equatable.dart';

import '../../../catalog/domain/entities/catalog_category.dart';

/// A featured store's banner on Home. Tapping it opens the store in the app
/// by [storeId] — never a URL from the response.
///
/// Or SSM's own marketing banner ([isSsmBanner]): an image with no store
/// behind it, so there's nothing to open.
class StorePromotion extends Equatable {
  final int id;

  /// Null only for SSM's own banner.
  final int? storeId;

  /// Shown in place of the banner when there's none or it fails to load.
  final String? storeName;

  /// Absolute http(s) URL of the phone banner (designed at 4:5); null when
  /// the admin uploaded none. Never null together with [storeName].
  final String? bannerUrl;

  /// Absolute http(s) URL; null when the store has no video.
  final String? videoUrl;

  /// The store's `ordering_mode`; null when the payload doesn't say.
  final CategoryOrderingMode? orderingMode;

  /// The store's `is_pharmacy`.
  final bool isPharmacy;

  const StorePromotion({
    required this.id,
    required int this.storeId,
    this.storeName,
    this.bannerUrl,
    this.videoUrl,
    this.orderingMode,
    this.isPharmacy = false,
  });

  const StorePromotion.ssmBanner({
    required this.id,
    required String this.bannerUrl,
  }) : storeId = null,
       storeName = null,
       videoUrl = null,
       orderingMode = null,
       isPharmacy = false;

  bool get isSsmBanner => storeId == null;

  bool get hasVideo => videoUrl != null;

  @override
  List<Object?> get props => [
    id,
    storeId,
    storeName,
    bannerUrl,
    videoUrl,
    orderingMode,
    isPharmacy,
  ];
}
