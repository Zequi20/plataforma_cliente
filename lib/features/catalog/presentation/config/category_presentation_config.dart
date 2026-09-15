import 'package:flutter/material.dart';

@immutable
class CategoryPresentation {
  const CategoryPresentation({
    required this.key,
    required this.icon,
    required this.iconColor,
    required this.order,
    this.label,
    this.aliases = const <String>[],
    this.iconAsset,
  });

  /// Canonical presentation key. It is not a catalog category identifier.
  final String key;
  final String? label;
  final IconData icon;
  final Color iconColor;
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
    key: 'mercado',
    label: 'Mercado',
    icon: Icons.shopping_cart_rounded,
    iconColor: Colors.teal,
    order: 10,
    aliases: ['supermercado', 'supermercados', 'abarrotes', 'market'],
  ),
  CategoryPresentation(
    key: 'comida',
    label: 'Comida',
    icon: Icons.local_pizza_rounded,
    iconColor: Colors.deepOrange,
    order: 20,
    aliases: ['alimentos', 'restaurante', 'restaurant', 'pizza', 'pizzas'],
  ),
  CategoryPresentation(
    key: 'helados',
    label: 'Helados',
    icon: Icons.icecream_rounded,
    iconColor: Colors.pink,
    order: 30,
    aliases: ['helado', 'postres'],
  ),
  CategoryPresentation(
    key: 'tiendas',
    label: 'Tiendas',
    icon: Icons.checkroom_rounded,
    iconColor: Colors.redAccent,
    order: 40,
    aliases: ['tienda', 'ropa', 'moda'],
  ),
  CategoryPresentation(
    key: 'bodegas',
    label: 'Bodegas',
    icon: Icons.liquor_rounded,
    iconColor: Colors.indigo,
    order: 50,
    aliases: ['bodega', 'bebidas', 'licoreria', 'licorería'],
  ),
  CategoryPresentation(
    key: 'floreria',
    label: 'Florería',
    icon: Icons.local_florist_rounded,
    iconColor: Colors.pinkAccent,
    order: 60,
    aliases: ['floristeria', 'flores'],
  ),
  CategoryPresentation(
    key: 'hogar',
    label: 'Hogar',
    icon: Icons.home_rounded,
    iconColor: Colors.brown,
    order: 70,
    aliases: ['casa', 'limpieza'],
  ),
  CategoryPresentation(
    key: 'farmacia',
    label: 'Farmacia',
    icon: Icons.medication_rounded,
    iconColor: Colors.red,
    order: 80,
    aliases: ['salud', 'medicamentos'],
  ),
  CategoryPresentation(
    key: 'servicios',
    label: 'Servicios',
    icon: Icons.miscellaneous_services_rounded,
    iconColor: Colors.amber,
    order: 90,
    aliases: ['servicio', 'mantenimiento'],
  ),
  CategoryPresentation(
    key: 'ferreteria',
    label: 'Ferretería',
    icon: Icons.handyman_rounded,
    iconColor: Colors.orange,
    order: 100,
    aliases: ['ferretería', 'herramientas', 'hardware'],
  ),
  CategoryPresentation(
    key: 'auxilio-mecanico',
    label: 'Auxilio Mecánico',
    icon: Icons.car_repair_rounded,
    iconColor: Colors.green,
    order: 110,
    aliases: [
      'auxilio mecanico',
      'mecanica',
      'mecánica',
      'automotriz',
      'taller',
    ],
  ),
  CategoryPresentation(
    key: 'gomeria',
    label: 'Gomería',
    icon: Icons.tire_repair_rounded,
    iconColor: Colors.blueGrey,
    order: 120,
    aliases: ['gomería', 'neumaticos', 'neumáticos', 'llantas'],
  ),
  CategoryPresentation(
    key: 'corte-de-cesped',
    label: 'Corte de Césped',
    icon: Icons.grass_rounded,
    iconColor: Colors.lightGreen,
    order: 130,
    aliases: ['corte de cesped', 'corte de césped', 'jardineria', 'jardinería'],
  ),
  CategoryPresentation(
    key: 'regalos',
    label: 'Regalos',
    icon: Icons.card_giftcard_rounded,
    iconColor: Colors.deepPurple,
    order: 140,
    aliases: ['regalo', 'obsequios'],
  ),
];

/// Single reusable visual fallback for categories unknown to the client.
const CategoryPresentation unknownCategoryPresentation = CategoryPresentation(
  key: 'unknown',
  icon: Icons.storefront_outlined,
  iconColor: Colors.blueGrey,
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
