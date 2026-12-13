import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/features/catalog/domain/entities/catalog_category.dart';
import 'package:ssm/features/home/presentation/utils/category_icon.dart';

CatalogCategory _category(String name, {String? nameEn, int id = 1}) =>
    CatalogCategory(id: id, name: name, nameEn: nameEn);

void main() {
  group('categoryIcon', () {
    test('gives the new Spices & Herbs category its own icon', () {
      expect(
        categoryIcon(_category('Spices & Herbs', id: 9)),
        Icons.spa_outlined,
      );
    });

    test('reads the English name when the shown name is Arabic', () {
      expect(
        categoryIcon(_category('صيدليات', nameEn: 'Pharmacy')),
        Icons.local_pharmacy_outlined,
      );
    });

    test('reads an Arabic-only name', () {
      expect(
        categoryIcon(_category('سوبر ماركت')),
        Icons.local_grocery_store_outlined,
      );
    });

    test('does not depend on the id', () {
      expect(
        categoryIcon(_category('Sweets', id: 3)),
        Icons.cake_outlined,
      );
    });

    test('an unknown category gets the generic icon', () {
      expect(categoryIcon(_category('Electronics')), Icons.category_outlined);
    });
  });
}
