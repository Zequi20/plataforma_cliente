import 'package:flutter/material.dart';

@immutable
class CategoryPresentation {
  const CategoryPresentation({
    required this.key,
    required this.icon,
    required this.order,
    this.label,
    this.aliases = const <String>[],
    this.iconAsset,
  });

  /// Canonical presentation key. It is not a catalog category identifier.
  final String key;
  final String? label;
  final IconData icon;
  final String? iconAsset;
  final int order;
  final List<String> aliases;
}

/// Presentation metadata for categories already known by the client design.
///
/// This registry must never be used to decide which categories are available:
/// availability continues to come exclusively from commerce metadata through
/// `availableCategoriesProvider`.
const List<CategoryPresentation> categoryPresentationConfig = [
  CategoryPresentation(
    key: 'comida',
    label: 'Comida',
    icon: Icons.restaurant_rounded,
    order: 10,
  ),
  CategoryPresentation(
    key: 'pizzas',
    label: 'Pizzas',
    icon: Icons.local_pizza_rounded,
    order: 11,
    aliases: ['pizza'],
  ),
  CategoryPresentation(
    key: 'hamburguesas',
    label: 'Hamburguesas',
    icon: Icons.lunch_dining_rounded,
    order: 12,
    aliases: ['hamburguesa', 'burger', 'burgers'],
  ),
  CategoryPresentation(
    key: 'supermercado',
    label: 'Supermercado',
    icon: Icons.local_grocery_store_rounded,
    order: 20,
    aliases: ['supermercados', 'mercado', 'abarrotes'],
  ),
  CategoryPresentation(
    key: 'bienestar',
    label: 'Bienestar',
    icon: Icons.spa_rounded,
    order: 30,
    aliases: ['salud', 'belleza'],
  ),
  CategoryPresentation(
    key: 'servicios',
    label: 'Servicios',
    icon: Icons.build_rounded,
    order: 40,
    aliases: ['servicio', 'mantenimiento'],
  ),
  CategoryPresentation(
    key: 'general',
    label: 'General',
    icon: Icons.storefront_rounded,
    order: 100,
  ),
];

/// Single reusable visual fallback for categories unknown to the client.
const CategoryPresentation unknownCategoryPresentation = CategoryPresentation(
  key: 'unknown',
  icon: Icons.storefront_outlined,
  order: 1000,
);

CategoryPresentation? categoryPresentationFor(String category) {
  final normalized = normalizeCategoryPresentationKey(category);
  if (normalized.isEmpty) return null;

  for (final presentation in categoryPresentationConfig) {
    if (normalizeCategoryPresentationKey(presentation.key) == normalized) {
      return presentation;
    }
    for (final alias in presentation.aliases) {
      if (normalizeCategoryPresentationKey(alias) == normalized) {
        return presentation;
      }
    }
  }
  return null;
}

String categoryPresentationLabel(String category) {
  final fallback = category.trim().isEmpty ? 'General' : category.trim();
  return categoryPresentationFor(fallback)?.label ?? fallback;
}

IconData categoryPresentationIcon(String category) {
  return categoryPresentationFor(category)?.icon ??
      unknownCategoryPresentation.icon;
}

int categoryPresentationOrder(String category) {
  return categoryPresentationFor(category)?.order ??
      unknownCategoryPresentation.order;
}

int compareCategoryPresentation(String a, String b) {
  final byOrder = categoryPresentationOrder(
    a,
  ).compareTo(categoryPresentationOrder(b));
  if (byOrder != 0) return byOrder;
  return categoryPresentationLabel(
    a,
  ).toLowerCase().compareTo(categoryPresentationLabel(b).toLowerCase());
}

String normalizeCategoryPresentationKey(String value) {
  var normalized = value.toLowerCase().trim();
  const replacements = <String, String>{
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };
  replacements.forEach((from, to) {
    normalized = normalized.replaceAll(from, to);
  });
  return normalized.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
}
