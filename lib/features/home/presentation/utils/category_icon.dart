import 'package:flutter/material.dart';

import '../../../catalog/domain/entities/catalog_category.dart';

/// The icon shown for [category] when it has no image (the backend sends
/// none today). Picked by the English name's keywords, never by id, so a
/// renamed or merged category (Bakery → Sweets) still gets a fitting icon,
/// and an unknown one a generic one.
IconData categoryIcon(CatalogCategory category) {
  final String name = '${category.nameEn ?? ''} ${category.name}'
      .toLowerCase();
  bool has(List<String> keywords) => keywords.any(name.contains);
  if (has(const <String>['spice', 'herb', 'بهار', 'توابل', 'عطار'])) {
    return Icons.spa_outlined;
  }
  if (has(const <String>['pharma', 'صيدل'])) {
    return Icons.local_pharmacy_outlined;
  }
  if (has(const <String>['supermarket', 'grocery', 'سوبر', 'بقال'])) {
    return Icons.local_grocery_store_outlined;
  }
  if (has(const <String>['fruit', 'vegetable', 'خضار', 'فواكه', 'خضر'])) {
    return Icons.eco_outlined;
  }
  if (has(const <String>['sweet', 'bakery', 'dessert', 'حلوي', 'حلا', 'مخبز'])) {
    return Icons.cake_outlined;
  }
  if (has(const <String>['meat', 'poultry', 'لحوم', 'دواجن'])) {
    return Icons.set_meal_outlined;
  }
  if (has(const <String>['cafe', 'coffee', 'drink', 'مقهى', 'قهوة', 'مشروب'])) {
    return Icons.local_cafe_outlined;
  }
  if (has(const <String>['restaurant', 'food', 'مطعم', 'مطاعم'])) {
    return Icons.restaurant_outlined;
  }
  return Icons.category_outlined;
}
