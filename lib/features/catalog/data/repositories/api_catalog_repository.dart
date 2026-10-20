import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/network/problem_details.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';

class ApiCatalogRepository implements CatalogRepository {
  ApiCatalogRepository({
    required Dio dio,
    this.authBaseUrl = AppEnv.authBaseUrl,
    this.productsBaseUrl = AppEnv.productsBaseUrl,
  }) : _dio = dio;

  final Dio _dio;
  final String authBaseUrl;
  final String productsBaseUrl;

  @override
  Future<List<Commerce>> listCommerces() async {
    try {
      final response = await _dio.get<Object?>(
        '$authBaseUrl/merchants',
        queryParameters: const {'limit': 20},
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );

      final items = _extractItems(response.data);
      return items
          .map(_mapCommerce)
          .whereType<Commerce>()
          .toList(growable: false);
    } on DioException catch (error) {
      throw CatalogException(_resolveCatalogError(error));
    }
  }

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    return _listItemsByType(
      commerceId: commerceId,
      type: CatalogItemType.product,
    );
  }

  @override
  Future<List<Product>> listServices({required String commerceId}) async {
    return _listItemsByType(
      commerceId: commerceId,
      type: CatalogItemType.service,
    );
  }

  @override
  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  }) async {
    final uniqueProductIds = <String>{
      for (final productId in productIds)
        if (productId.trim().isNotEmpty) productId.trim(),
    };

    return Future.wait<ProductAvailabilityCheck>([
      for (final productId in uniqueProductIds)
        _checkSingleProductAvailability(
          commerceId: commerceId,
          productId: productId,
        ),
    ]);
  }

  Future<ProductAvailabilityCheck> _checkSingleProductAvailability({
    required String commerceId,
    required String productId,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '$productsBaseUrl/products/${Uri.encodeComponent(productId)}',
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
      final responseMap = _asMap(response.data);
      final productPayload = responseMap == null
          ? response.data
          : _asMap(responseMap['data']) ?? responseMap;
      final product = _mapProduct(
        productPayload,
        fallbackCommerceId: commerceId,
        fallbackType: CatalogItemType.product,
      );

      return ProductAvailabilityCheck(
        productId: productId,
        currentProduct: product,
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) {
        return ProductAvailabilityCheck(
          productId: productId,
          currentProduct: null,
        );
      }
      throw CatalogException(_resolveCatalogError(error));
    }
  }

  Future<List<Product>> _listItemsByType({
    required String commerceId,
    required CatalogItemType type,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '$productsBaseUrl/products',
        queryParameters: <String, Object?>{
          'merchantId': _intOrString(commerceId),
          'type': type.apiValue,
          'limit': 50,
        },
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
      final items = _extractItems(response.data);
      return items
          .map(
            (item) => _mapProduct(
              item,
              fallbackCommerceId: commerceId,
              fallbackType: type,
            ),
          )
          .whereType<Product>()
          .where((item) => item.type == type && item.isVisibleInCustomerCatalog)
          .toList(growable: false);
    } on DioException catch (error) {
      throw CatalogException(_resolveCatalogError(error));
    }
  }

  Commerce? _mapCommerce(Object? value) {
    final json = _asMap(value);
    if (json == null) return null;

    final id = _readString(json, const ['id', 'merchantId', 'merchant_id']);
    final name = _readString(json, const [
      'name',
      'merchantName',
      'businessName',
      'displayName',
    ]);
    if (id == null || name == null) return null;

    final metadata = _asJsonMap(json['metadata']);
    final categories = _readCommerceCategories(json, metadata);
    final primaryCategory = categories.isEmpty ? null : categories.first.name;
    final metadataDescription = metadata == null
        ? null
        : _readString(metadata, const ['description', 'details', 'summary']);

    return Commerce(
      id: id,
      name: name,
      category: primaryCategory,
      categories: categories,
      description: metadataDescription,
      deliveryMinutes:
          _readInt(json, const [
            'deliveryMinutes',
            'estimatedDeliveryMinutes',
            'etaMinutes',
          ]) ??
          30,
      rating:
          _readDouble(json, const ['rating', 'avgRating', 'averageRating']) ??
          0,
      isOpen: _readCommerceIsOpen(json, metadata),
      imageUrl:
          (metadata == null
              ? null
              : _readString(metadata, const ['imageUrl'])) ??
          _readString(json, const ['imageUrl']),
    );
  }

  List<CommerceCategory> _readCommerceCategories(
    Map<String, dynamic> json,
    Map<String, dynamic>? metadata,
  ) {
    final categories = <CommerceCategory>[];

    for (final source in <Map<String, dynamic>>[?metadata, json]) {
      final rawCategories = _asList(source['categories']);
      if (rawCategories != null) {
        for (final rawCategory in rawCategories) {
          final category = _mapCommerceCategory(rawCategory);
          if (category != null) categories.add(category);
        }
      }

      final singleCategory = _mapCommerceCategory(source['category']);
      if (singleCategory != null) categories.add(singleCategory);

      final categoryName = _readString(source, const ['categoryName']);
      if (categoryName != null) {
        categories.add(CommerceCategory(name: categoryName));
      }
    }

    return List<CommerceCategory>.unmodifiable(categories);
  }

  CommerceCategory? _mapCommerceCategory(Object? value) {
    final map = _asMap(value);
    if (map != null) {
      final id = _readString(map, const ['id']);
      final code = _readString(map, const ['code']);
      final slug = _readString(map, const ['slug']);
      final name =
          _readString(map, const ['name', 'label', 'title']) ?? code ?? slug;
      if (name == null || name.trim().isEmpty) return null;
      return CommerceCategory(name: name, id: id, code: code, slug: slug);
    }

    if (value == null) return null;
    final name = value.toString().trim();
    if (name.isEmpty) return null;
    return CommerceCategory(name: name);
  }

  bool _readCommerceIsOpen(
    Map<String, dynamic> json,
    Map<String, dynamic>? metadata,
  ) {
    final directValue = _readBool(json, const ['isOpen', 'is_open', 'open']);
    if (directValue != null) return directValue;

    final metadataValue = metadata == null
        ? null
        : _readBool(metadata, const ['isOpen', 'is_open', 'open']);
    if (metadataValue != null) return metadataValue;

    final directClosedValue = _readBool(json, const [
      'isClosed',
      'is_closed',
      'closed',
    ]);
    if (directClosedValue != null) return !directClosedValue;

    final metadataClosedValue = metadata == null
        ? null
        : _readBool(metadata, const ['isClosed', 'is_closed', 'closed']);
    if (metadataClosedValue != null) return !metadataClosedValue;

    return true;
  }

  Product? _mapProduct(
    Object? value, {
    required String fallbackCommerceId,
    required CatalogItemType fallbackType,
  }) {
    final json = _asMap(value);
    if (json == null) return null;

    final id = _readString(json, const ['id', 'productId', 'product_id']);
    final name = _readString(json, const ['name', 'title']);
    if (id == null || name == null) return null;
    final metadata = _asJsonMap(json['metadata']);
    final available = _readBool(json, const [
      'available',
      'isAvailable',
      'is_available',
    ]);
    final resolvedAvailable = available ?? true;
    final directDescription = _readString(json, const [
      'description',
      'details',
      'summary',
    ]);
    final metadataDescription = metadata == null
        ? null
        : _readString(metadata, const ['description', 'details', 'summary']);
    final serviceModeRaw =
        _readString(json, const ['serviceMode', 'service_mode']) ??
        (metadata == null
            ? null
            : _readString(metadata, const ['serviceMode', 'service_mode']));

    return Product(
      id: id,
      commerceId:
          _readString(json, const ['merchantId', 'commerceId']) ??
          fallbackCommerceId,
      name: name,
      description: directDescription ?? metadataDescription ?? '',
      price: _readDouble(json, const ['price', 'unitPrice']) ?? 0,
      currency: _readString(json, const ['currency', 'orderCurrency']) ?? 'PYG',
      available: resolvedAvailable,
      availabilityStatus: productAvailabilityStatusFromRaw(
        _readString(json, const [
          'availabilityStatus',
          'availability_status',
          'status',
        ]),
        fallback: resolvedAvailable
            ? ProductAvailabilityStatus.available
            : ProductAvailabilityStatus.paused,
      ),
      imageUrl:
          (metadata == null
              ? null
              : _readString(metadata, const ['imageUrl', 'image_url'])) ??
          _readString(json, const ['imageUrl', 'image_url']),
      metadataDescription: metadataDescription,
      sku:
          _readString(json, const [
            'sku',
            'SKU',
            'productSku',
            'product_sku',
          ]) ??
          (metadata == null
              ? null
              : _readString(metadata, const [
                  'sku',
                  'SKU',
                  'productSku',
                  'product_sku',
                ])),
      category: _readProductCategory(json, metadata),
      type: catalogItemTypeFromRaw(
        _readString(json, const ['type', 'itemType', 'productType']),
        fallback: fallbackType,
      ),
      // products-svc resolves legacy values in `fulfillment`; metadata keeps
      // the stored text (e.g. `local`).
      serviceMode:
          serviceModeFromFulfillment(_asFulfillmentMap(json['fulfillment'])) ??
          (serviceModeRaw == null ? null : serviceModeFromRaw(serviceModeRaw)),
      serviceDurationMinutes: metadata == null
          ? null
          : _readInt(metadata, const ['durationMinutes', 'duration']),
      serviceRequiresAppointment: metadata == null
          ? null
          : _readBool(metadata, const [
              'requiresAppointment',
              'appointmentRequired',
            ]),
    );
  }

  String? _readProductCategory(
    Map<String, dynamic> json,
    Map<String, dynamic>? metadata,
  ) {
    for (final source in <Map<String, dynamic>>[json, ?metadata]) {
      final namedCategory = _readString(source, const [
        'categoryName',
        'category_name',
      ]);
      if (namedCategory != null) return namedCategory;

      final rawCategory = source['category'];
      final categoryMap = _asMap(rawCategory);
      if (categoryMap != null) {
        final nestedName = _readString(categoryMap, const [
          'name',
          'label',
          'title',
        ]);
        if (nestedName != null) return nestedName;
        continue;
      }
      if (rawCategory != null) {
        final category = rawCategory.toString().trim();
        if (category.isNotEmpty) return category;
      }
    }
    return null;
  }

  List<Object?> _extractItems(Object? payload) {
    final list = _asList(payload);
    if (list != null) return list;

    final map = _asMap(payload);
    if (map == null) return const [];

    for (final key in const [
      'data',
      'items',
      'results',
      'merchants',
      'products',
    ]) {
      final items = _asList(map[key]);
      if (items != null) return items;
    }

    return const [];
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, dynamic item) => MapEntry(key.toString(), item));
    }
    return null;
  }

  Map<String, dynamic>? _asJsonMap(Object? value) {
    final mapValue = _asMap(value);
    if (mapValue != null) return mapValue;

    if (value is! String) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    try {
      return _asMap(jsonDecode(trimmed));
    } on FormatException {
      return null;
    }
  }

  List<Object?>? _asList(Object? value) {
    if (value is List<Object?>) return value;
    if (value is List) {
      return value.cast<Object?>();
    }
    return null;
  }

  String? _readString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      final value = raw.toString().trim();
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  Object _intOrString(String value) {
    final trimmedValue = value.trim();
    return int.tryParse(trimmedValue) ?? trimmedValue;
  }

  int? _readInt(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      if (raw is int) return raw;
      if (raw is num) return raw.round();
      if (raw is String) {
        final intValue = int.tryParse(raw.trim());
        if (intValue != null) return intValue;
        final doubleValue = double.tryParse(raw.trim());
        if (doubleValue != null) return doubleValue.round();
      }
    }
    return null;
  }

  bool? _readBool(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      if (raw is bool) return raw;
      if (raw is num) return raw != 0;
      if (raw is String) {
        final normalized = raw.trim().toLowerCase();
        if (normalized.isEmpty) continue;
        if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
          return true;
        }
        if (normalized == 'false' || normalized == '0' || normalized == 'no') {
          return false;
        }
      }
    }
    return null;
  }

  double? _readDouble(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      if (raw is double) return raw;
      if (raw is num) return raw.toDouble();
      if (raw is String) {
        final value = double.tryParse(raw.trim());
        if (value != null) return value;
      }
    }
    return null;
  }

  String _resolveCatalogError(DioException error) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    final problemMessage = safeProblemMessage(
      problem,
      preferViolation: statusCode == 400,
    );
    if (problemMessage != null) {
      return problemMessage;
    }

    if (statusCode == null) {
      return 'No se pudo conectar con el catálogo.';
    }
    if (statusCode == 400) {
      return 'No se pudo consultar el catálogo porque la solicitud no es válida.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'Tu cuenta no permite consultar el catálogo.';
    }
    if (statusCode == 404) {
      return 'No encontramos información en el catálogo.';
    }
    if (statusCode == 429) {
      return 'Realizaste demasiados intentos. Intenta más tarde.';
    }
    if (statusCode >= 500) {
      return 'El catálogo no está disponible por el momento.';
    }
    return 'No se pudo consultar el catálogo.';
  }

  Map<String, dynamic>? _asFulfillmentMap(Object? value) {
    if (value is! Map) return null;
    final map = value.map(
      (key, dynamic item) => MapEntry(key.toString(), item),
    );
    // `source: DEFAULT` means no explicit mode: keep hasExplicitServiceMode
    // false by falling back to metadata (absent there too).
    if (map['source']?.toString().toUpperCase() == 'DEFAULT') return null;
    return map;
  }
}
