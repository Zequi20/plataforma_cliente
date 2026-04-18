import 'package:flutter/foundation.dart';

enum CatalogItemType {
  product(apiValue: 'PRODUCT', label: 'Producto'),
  service(apiValue: 'SERVICE', label: 'Servicio');

  const CatalogItemType({required this.apiValue, required this.label});

  final String apiValue;
  final String label;

  bool get isProduct => this == CatalogItemType.product;
  bool get isService => this == CatalogItemType.service;
}

CatalogItemType catalogItemTypeFromRaw(
  String? raw, {
  CatalogItemType fallback = CatalogItemType.product,
}) {
  if (raw == null) return fallback;
  final normalized = raw.trim().toUpperCase().replaceAll('-', '_');
  if (normalized == CatalogItemType.service.apiValue) {
    return CatalogItemType.service;
  }
  if (normalized == CatalogItemType.product.apiValue) {
    return CatalogItemType.product;
  }
  return fallback;
}

@immutable
class Product {
  const Product({
    required this.id,
    required this.commerceId,
    required this.name,
    required this.description,
    required this.price,
    this.currency = 'PYG',
    this.imageUrl,
    this.type = CatalogItemType.product,
    this.serviceDurationMinutes,
    this.serviceRequiresAppointment,
  });

  final String id;
  final String commerceId;
  final String name;
  final String description;
  final double price;
  final String currency;
  final String? imageUrl;
  final CatalogItemType type;
  final int? serviceDurationMinutes;
  final bool? serviceRequiresAppointment;
}
