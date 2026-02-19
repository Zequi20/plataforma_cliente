import 'package:dio/dio.dart';

import '../../../../core/config/app_env.dart';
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
    final response = await _dio.get<Object?>(
      '$authBaseUrl/merchants',
      queryParameters: const {'limit': 20},
      options: Options(headers: const {'Accept': 'application/json'}),
    );

    final items = _extractItems(response.data);
    return items
        .map(_mapCommerce)
        .whereType<Commerce>()
        .toList(growable: false);
  }

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    final response = await _dio.get<Object?>(
      '$productsBaseUrl/products',
      queryParameters: {'merchantId': commerceId, 'limit': 50},
      options: Options(headers: const {'Accept': 'application/json'}),
    );

    final items = _extractItems(response.data);
    return items
        .map((item) => _mapProduct(item, fallbackCommerceId: commerceId))
        .whereType<Product>()
        .toList(growable: false);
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

    return Commerce(
      id: id,
      name: name,
      category:
          _readString(json, const ['category', 'categoryName', 'type']) ??
          'General',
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
    );
  }

  Product? _mapProduct(Object? value, {required String fallbackCommerceId}) {
    final json = _asMap(value);
    if (json == null) return null;

    final id = _readString(json, const ['id', 'productId', 'product_id']);
    final name = _readString(json, const ['name', 'title']);
    if (id == null || name == null) return null;

    return Product(
      id: id,
      commerceId:
          _readString(json, const ['merchantId', 'commerceId']) ??
          fallbackCommerceId,
      name: name,
      description:
          _readString(json, const ['description', 'details', 'summary']) ?? '',
      price: _readDouble(json, const ['price', 'unitPrice']) ?? 0,
    );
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
}
