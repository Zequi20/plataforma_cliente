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

enum ProductAvailabilityStatus { available, paused, outOfStock, inactive }

extension ProductAvailabilityStatusPresentation on ProductAvailabilityStatus {
  String get label {
    return switch (this) {
      ProductAvailabilityStatus.available => 'Disponible',
      ProductAvailabilityStatus.paused => 'No disponible temporalmente',
      ProductAvailabilityStatus.outOfStock => 'Sin stock',
      ProductAvailabilityStatus.inactive => 'No disponible',
    };
  }

  String get customerDescription {
    return switch (this) {
      ProductAvailabilityStatus.available =>
        'Disponible para agregar al carrito y comprar.',
      ProductAvailabilityStatus.paused =>
        'El comercio no lo ofrece temporalmente. No puedes agregarlo ni comprarlo.',
      ProductAvailabilityStatus.outOfStock =>
        'No tiene stock en este momento. No puedes agregarlo ni comprarlo.',
      ProductAvailabilityStatus.inactive =>
        'El comercio ya no lo ofrece. No está disponible para comprar.',
    };
  }

  bool get isVisibleInCustomerCatalog {
    return this != ProductAvailabilityStatus.inactive;
  }
}

ProductAvailabilityStatus productAvailabilityStatusFromRaw(
  String? raw, {
  ProductAvailabilityStatus fallback = ProductAvailabilityStatus.available,
}) {
  final normalized = raw?.trim().toUpperCase().replaceAll('-', '_');
  return switch (normalized) {
    'AVAILABLE' => ProductAvailabilityStatus.available,
    'PAUSED' => ProductAvailabilityStatus.paused,
    'OUT_OF_STOCK' => ProductAvailabilityStatus.outOfStock,
    'INACTIVE' => ProductAvailabilityStatus.inactive,
    _ => fallback,
  };
}

enum ServiceMode {
  delivery(apiValue: 'delivery', label: 'Solo con entrega a domicilio'),
  local(apiValue: 'local', label: 'Solo con retiro en local'),
  both(apiValue: 'both', label: 'Entrega a domicilio o retiro en local');

  const ServiceMode({required this.apiValue, required this.label});

  final String apiValue;
  final String label;

  bool get supportsDelivery => this != ServiceMode.local;
  bool get supportsLocal => this != ServiceMode.delivery;
}

ServiceMode serviceModeFromRaw(
  String? raw, {
  ServiceMode fallback = ServiceMode.both,
}) {
  if (raw == null) return fallback;
  final normalized = raw.trim().toLowerCase().replaceAll('-', '_');
  if (normalized == ServiceMode.delivery.apiValue) {
    return ServiceMode.delivery;
  }
  if (normalized == ServiceMode.local.apiValue) {
    return ServiceMode.local;
  }
  if (normalized == ServiceMode.both.apiValue) {
    return ServiceMode.both;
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
    this.available = true,
    this.availabilityStatus = ProductAvailabilityStatus.available,
    this.imageUrl,
    this.metadataDescription,
    this.sku,
    this.category,
    this.type = CatalogItemType.product,
    ServiceMode? serviceMode,
    this.serviceDurationMinutes,
    this.serviceRequiresAppointment,
  }) : serviceMode = serviceMode ?? ServiceMode.both,
       hasExplicitServiceMode = serviceMode != null;

  final String id;
  final String commerceId;
  final String name;
  final String description;
  final double price;
  final String currency;
  final bool available;
  final ProductAvailabilityStatus availabilityStatus;
  final String? imageUrl;
  final String? metadataDescription;
  final String? sku;
  final String? category;
  final CatalogItemType type;
  final ServiceMode serviceMode;
  final bool hasExplicitServiceMode;
  final int? serviceDurationMinutes;
  final bool? serviceRequiresAppointment;

  bool get isPurchasable {
    return available &&
        availabilityStatus == ProductAvailabilityStatus.available;
  }

  bool get isVisibleInCustomerCatalog {
    return availabilityStatus.isVisibleInCustomerCatalog;
  }
}
