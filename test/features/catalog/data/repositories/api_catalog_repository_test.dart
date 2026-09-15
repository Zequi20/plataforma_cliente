import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/catalog/data/repositories/api_catalog_repository.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';

void main() {
  test(
    'returns visible states and defensively hides inactive products',
    () async {
      final dio = Dio();
      dio.httpClientAdapter = _CallbackAdapter((request) {
        expect(request.path, 'https://products.test/api/v1/products');
        expect(request.queryParameters['merchantId'], 10);
        expect(request.queryParameters['type'], 'PRODUCT');
        expect(request.queryParameters.containsKey('available'), isFalse);

        return _jsonResponse(
          statusCode: 200,
          data: <String, Object?>{
            'data': <Object?>[
              <String, Object?>{
                'id': 1,
                'merchantId': 10,
                'type': 'PRODUCT',
                'name': 'Disponible',
                'price': 1000,
                'currency': 'PYG',
                'available': true,
                'availabilityStatus': 'AVAILABLE',
              },
              <String, Object?>{
                'id': 2,
                'merchantId': 10,
                'type': 'PRODUCT',
                'name': 'Pausado',
                'price': 1000,
                'currency': 'PYG',
                'available': false,
                'availabilityStatus': 'PAUSED',
              },
              <String, Object?>{
                'id': 3,
                'merchantId': 10,
                'type': 'PRODUCT',
                'name': 'Sin stock inconsistente',
                'price': 1000,
                'currency': 'PYG',
                'available': true,
                'availabilityStatus': 'OUT_OF_STOCK',
              },
              <String, Object?>{
                'id': 4,
                'merchantId': 10,
                'type': 'PRODUCT',
                'name': 'Inactivo',
                'price': 1000,
                'currency': 'PYG',
                'available': false,
                'availabilityStatus': 'INACTIVE',
              },
            ],
          },
        );
      });
      final repository = ApiCatalogRepository(
        dio: dio,
        productsBaseUrl: 'https://products.test/api/v1',
      );

      final products = await repository.listProducts(commerceId: '10');

      expect(products, hasLength(3));
      expect(
        products.map((product) => product.availabilityStatus),
        <ProductAvailabilityStatus>[
          ProductAvailabilityStatus.available,
          ProductAvailabilityStatus.paused,
          ProductAvailabilityStatus.outOfStock,
        ],
      );
      expect(products.where((product) => product.isPurchasable), hasLength(1));
      expect(products.any((product) => product.name == 'Inactivo'), isFalse);
    },
  );

  test('checks current availability and preserves missing products', () async {
    final dio = Dio();
    dio.httpClientAdapter = _CallbackAdapter((request) {
      final productId = request.path.split('/').last;
      if (productId == '3') {
        return _jsonResponse(
          statusCode: 404,
          data: const <String, Object?>{'title': 'Product not found'},
        );
      }

      final isAvailable = productId == '1';
      return _jsonResponse(
        statusCode: 200,
        data: <String, Object?>{
          'id': int.parse(productId),
          'merchantId': 10,
          'type': 'PRODUCT',
          'name': isAvailable ? 'Disponible actualizado' : 'Sin stock',
          'price': isAvailable ? 2500 : 1000,
          'currency': 'PYG',
          'available': isAvailable,
          'availabilityStatus': isAvailable ? 'AVAILABLE' : 'OUT_OF_STOCK',
        },
      );
    });
    final repository = ApiCatalogRepository(
      dio: dio,
      productsBaseUrl: 'https://products.test/api/v1',
    );

    final checks = await repository.checkProductAvailability(
      commerceId: '10',
      productIds: const <String>['1', '2', '3'],
    );

    expect(checks, hasLength(3));
    expect(checks[0].isPurchasableFor('10'), isTrue);
    expect(checks[0].currentProduct?.price, 2500);
    expect(checks[1].isPurchasableFor('10'), isFalse);
    expect(
      checks[1].currentProduct?.availabilityStatus,
      ProductAvailabilityStatus.outOfStock,
    );
    expect(checks[2].currentProduct, isNull);
  });

  test('maps optional product detail fields from the API response', () async {
    final dio = Dio();
    dio.httpClientAdapter = _CallbackAdapter((request) {
      expect(request.queryParameters['type'], 'SERVICE');
      return _jsonResponse(
        statusCode: 200,
        data: <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 7,
              'merchantId': 10,
              'type': 'SERVICE',
              'name': 'Servicio detallado',
              'description': 'Descripción principal',
              'sku': 'SERV-007',
              'price': 5000,
              'metadata': <String, Object?>{
                'category': <String, Object?>{'name': 'Mantenimiento'},
                'service_mode': 'local',
              },
            },
          ],
        },
      );
    });
    final repository = ApiCatalogRepository(
      dio: dio,
      productsBaseUrl: 'https://products.test/api/v1',
    );

    final services = await repository.listServices(commerceId: '10');

    expect(services, hasLength(1));
    expect(services.single.description, 'Descripción principal');
    expect(services.single.sku, 'SERV-007');
    expect(services.single.category, 'Mantenimiento');
    expect(services.single.hasExplicitServiceMode, isTrue);
    expect(services.single.serviceMode, ServiceMode.local);
  });

  test('maps multiple commerce categories without extra requests', () async {
    var requestCount = 0;
    final dio = Dio();
    dio.httpClientAdapter = _CallbackAdapter((request) {
      requestCount++;
      expect(request.path, 'https://auth.test/api/v1/merchants');
      return _jsonResponse(
        statusCode: 200,
        data: <String, Object?>{
          'data': <Object?>[
            <String, Object?>{
              'id': 'merchant-1',
              'name': 'Local mixto',
              'metadata': <String, Object?>{
                'categories': <Object?>[
                  <String, Object?>{
                    'id': 'food',
                    'code': 'FOOD',
                    'slug': 'comida',
                    'name': 'Comida',
                  },
                  <String, Object?>{'slug': 'pharmacy', 'name': 'Farmacia'},
                  null,
                  '',
                ],
              },
            },
          ],
        },
      );
    });
    final repository = ApiCatalogRepository(
      dio: dio,
      authBaseUrl: 'https://auth.test/api/v1',
    );

    final commerces = await repository.listCommerces();

    expect(requestCount, 1);
    expect(commerces, hasLength(1));
    expect(commerces.single.category, 'Comida');
    expect(commerces.single.categories, hasLength(2));
    expect(commerces.single.categories.first.id, 'food');
    expect(commerces.single.categories.last.slug, 'pharmacy');
  });
}

typedef _RequestCallback =
    FutureOr<ResponseBody> Function(RequestOptions request);

class _CallbackAdapter implements HttpClientAdapter {
  _CallbackAdapter(this.callback);

  final _RequestCallback callback;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return callback(options);
  }
}

ResponseBody _jsonResponse({required int statusCode, Object? data}) {
  return ResponseBody.fromString(
    data == null ? '' : jsonEncode(data),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}
