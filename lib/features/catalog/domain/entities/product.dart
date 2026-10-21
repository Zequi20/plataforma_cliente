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

/// Fulfillment modes of a catalog item, shared with the API (H05). They apply
/// to products and services alike.
enum ServiceMode {
  delivery(apiValue: 'DELIVERY', label: 'Solo con entrega a domicilio'),
  local(apiValue: 'PICKUP', label: 'Solo con retiro en local'),
  both(apiValue: 'BOTH', label: 'Entrega a domicilio o retiro en local'),

  /// An explicit value the contract does not know. It enables nothing: the
  /// API rejects the item until the merchant fixes it.
  invalid(apiValue: 'INVALID', label: 'Modalidad no disponible');

  const ServiceMode({required this.apiValue, required this.label});

  final String apiValue;
  final String label;

  bool get supportsDelivery =>
      this == ServiceMode.delivery || this == ServiceMode.both;
  bool get supportsLocal =>
      this == ServiceMode.local || this == ServiceMode.both;

  /// For a SERVICE the mode says where it is performed, never how it travels:
  /// services are always arranged by the merchant, without a courier.
  String get serviceLabel => switch (this) {
    ServiceMode.delivery => 'En tu domicilio',
    ServiceMode.local => 'En el local',
    ServiceMode.both => 'En tu domicilio o en el local',
    ServiceMode.invalid => label,
  };
}

/// Canonical values and aliases accepted by the API: DELIVERY/delivery,
/// PICKUP/pickup/local (pickup only, never both) and BOTH/both. Case, spaces
/// and `-` are ignored. Anything else is [ServiceMode.invalid]; use [fallback]
/// only when the value is absent.
ServiceMode serviceModeFromRaw(
  String? raw, {
  ServiceMode fallback = ServiceMode.both,
}) {
  if (raw == null) return fallback;
  final normalized = raw.trim().toUpperCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  return switch (normalized) {
    'DELIVERY' => ServiceMode.delivery,
    'PICKUP' || 'LOCAL' => ServiceMode.local,
    'BOTH' => ServiceMode.both,
    _ => ServiceMode.invalid,
  };
}

/// Reads the `fulfillment` object products-svc publishes
/// (`{ mode, source, fulfillmentTypes }`). Returns null when it is absent.
/// `mode` wins: a service is always ordered as PICKUP, so its
/// `fulfillmentTypes` no longer say where it is performed.
ServiceMode? serviceModeFromFulfillment(Map<String, dynamic>? fulfillment) {
  if (fulfillment == null) return null;
  final source = fulfillment['source']?.toString().trim().toUpperCase();
  if (source == 'INVALID') return ServiceMode.invalid;
  final mode = fulfillment['mode']?.toString();
  if (mode != null) return serviceModeFromRaw(mode);
  final types = fulfillment['fulfillmentTypes'];
  if (types is List) {
    final normalized = <String>{
      for (final type in types) type.toString().trim().toUpperCase(),
    };
    final delivery = normalized.contains('DELIVERY');
    final pickup = normalized.contains('PICKUP');
    if (delivery && pickup) return ServiceMode.both;
    if (delivery) return ServiceMode.delivery;
    if (pickup) return ServiceMode.local;
    return ServiceMode.invalid;
  }
  return null;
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

  String get serviceModeLabel =>
      type.isService ? serviceMode.serviceLabel : serviceMode.label;
}
