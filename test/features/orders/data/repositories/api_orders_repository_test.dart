import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/api_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_item_input.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';

void main() {
  test('requests only the authenticated customer orders', () async {
    final dio = Dio();
    late RequestOptions capturedRequest;

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          capturedRequest = options;
          handler.resolve(
            Response<Object?>(
              requestOptions: options,
              statusCode: 200,
              data: const <String, Object?>{'data': <Object>[]},
            ),
          );
        },
      ),
    );

    final repository = ApiOrdersRepository(
      dio: dio,
      baseUrl: 'https://orders.test/api/v1',
    );

    await repository.listOrders(limit: 25);

    expect(capturedRequest.path, 'https://orders.test/api/v1/orders');
    expect(capturedRequest.queryParameters['roleScope'], 'customer');
    expect(capturedRequest.queryParameters['limit'], 25);
    expect(capturedRequest.queryParameters['roleScope'], isNot('admin'));
  });

  test(
    'maps order version and update timestamp for realtime reconciliation',
    () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<Object?>(
                requestOptions: options,
                statusCode: 200,
                data: const <String, Object?>{
                  'data': <Object?>[
                    <String, Object?>{
                      'id': 77,
                      'status': 'ASSIGNED',
                      'version': 4,
                      'updatedAt': '2026-09-02T17:15:00Z',
                      'items': <Object?>[],
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final repository = ApiOrdersRepository(
        dio: dio,
        baseUrl: 'https://orders.test/api/v1',
      );

      final orders = await repository.listOrders();

      expect(orders.single.version, 4);
      expect(orders.single.updatedAt, DateTime.utc(2026, 9, 2, 17, 15));
    },
  );

  test('maps technical availability conflicts to actionable copy', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response<Object?>(
                requestOptions: options,
                statusCode: 409,
                data: const <String, Object?>{
                  'type': 'urn:y4pido:problem:cart-products-unavailable',
                  'title': 'Unavailable items',
                  'status': 409,
                  'detail': 'Catalog items not available: 42',
                  'code': 'CART_PRODUCTS_UNAVAILABLE',
                  'unavailableProducts': <Object?>[
                    <String, Object?>{
                      'productId': 42,
                      'availabilityStatus': 'OUT_OF_STOCK',
                    },
                  ],
                },
              ),
            ),
          );
        },
      ),
    );
    final repository = ApiOrdersRepository(
      dio: dio,
      baseUrl: 'https://orders.test/api/v1',
    );

    try {
      await repository.createOrder(
        merchantId: '10',
        fulfillmentType: OrderFulfillmentType.pickup,
        currency: 'PYG',
        items: const <OrderItemInput>[
          OrderItemInput(productId: '42', quantity: 1),
        ],
      );
      fail('Expected an availability conflict.');
    } on OrderCreationException catch (error) {
      expect(error.failure, OrderCreationFailure.unavailableProducts);
      expect(error.unavailableProductIds, <String>['42']);
      expect(error.message, contains('Actualiza el carrito'));
      expect(error.message, isNot(contains('Catalog items not available')));
    }
  });
}
