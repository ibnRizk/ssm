import 'package:equatable/equatable.dart';

/// How customers order from a store type (`ordering_mode`, set by the
/// admin per category).
enum CategoryOrderingMode {
  /// Browse the products and use the cart.
  catalog,

  /// Send a request (text or photos) for the store to price.
  request,
}

/// A store type of the current zone (restaurants, supermarkets, …) — the
/// stores under it are listed by its [id].
class CatalogCategory extends Equatable {
  final int id;

  /// As the backend localized it for the request's language.
  final String name;

  /// Per-language names; null when the backend doesn't send them.
  final String? nameAr;
  final String? nameEn;

  /// Null when the backend has no usable image — show an icon instead.
  final String? imageUrl;

  /// [CategoryOrderingMode.catalog] unless the backend says otherwise.
  final CategoryOrderingMode orderingMode;

  const CatalogCategory({
    required this.id,
    required this.name,
    this.nameAr,
    this.nameEn,
    this.imageUrl,
    this.orderingMode = CategoryOrderingMode.catalog,
  });

  /// The backend's store type for pharmacies (`GET /categories/stores/3`
  /// stays live even when the category is hidden from the app).
  static const int pharmacyId = 3;

  /// Opens the pharmacy request itself, not a store list: no pharmacy has
  /// to be picked, or even exist in the zone. This is about the category
  /// only — for a store, its `ordering_mode` / `is_pharmacy` decide.
  bool get isPharmacy => id == pharmacyId;

  bool get takesRequests => orderingMode == CategoryOrderingMode.request;

  /// The name in [languageCode] (`ar` / `en`), else [name]. The cached
  /// [name] was localized for whichever language was active when it was
  /// fetched, so this follows a language switch without a refetch.
  String nameFor(String languageCode) =>
      switch (languageCode) {
        'ar' => nameAr,
        'en' => nameEn,
        _ => null,
      } ??
      name;

  @override
  List<Object?> get props => [
    id,
    name,
    nameAr,
    nameEn,
    imageUrl,
    orderingMode,
  ];
}
