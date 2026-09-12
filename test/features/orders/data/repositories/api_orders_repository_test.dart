import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/api_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/operational_message.dart';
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

  test('requests and maps paginated operational message history', () async {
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
              data: const <String, Object?>{
                'data': <Object?>[
                  <String, Object?>{
                    'id': 17,
                    'orderId': 123,
                    'senderId': 401,
                    'courierId': 501,
                    'type': 'ARRIVING',
                    'text': 'Estoy llegando.',
                    'createdAt': '2026-09-11T18:00:00Z',
                  },
                ],
                'cursor': 17,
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

    final page = await repository.listOperationalMessages(
      orderId: '123',
      limit: 1,
      cursor: '8',
    );

    expect(
      capturedRequest.path,
      'https://orders.test/api/v1/orders/123/messages',
    );
    expect(capturedRequest.queryParameters['limit'], 1);
    expect(capturedRequest.queryParameters['cursor'], '8');
    expect(page.messages.single.type, OperationalMessageType.arriving);
    expect(page.nextCursor, '17');
  });

  test(
    'sends a predefined operational message with the canonical API value',
    () async {
      final dio = Dio();
      late RequestOptions capturedRequest;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedRequest = options;
            handler.resolve(
              Response<Object?>(
                requestOptions: options,
                statusCode: 201,
                data: const <String, Object?>{
                  'data': <String, Object?>{
                    'id': 17,
                    'orderId': 123,
                    'senderId': 401,
                    'courierId': 501,
                    'type': 'TRAFFIC_DELAY',
                    'text': 'Hay mucho tráfico, voy a demorarme.',
                    'createdAt': '2026-09-11T18:00:00Z',
                  },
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

      final message = await repository.sendOperationalMessage(
        orderId: '123',
        type: OperationalMessageType.trafficDelay,
      );

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.path,
        'https://orders.test/api/v1/orders/123/messages',
      );
      expect(capturedRequest.data, <String, Object?>{'type': 'TRAFFIC_DELAY'});
      expect(message.id, '17');
    },
  );

  test('maps backend conflicts to a typed operational message failure', () async {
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
                  'type': 'urn:y4pido:problem:order-not-active',
                  'title': 'Message cannot be sent',
                  'status': 409,
                  'detail':
                      'Operational messages can only be sent for active deliveries',
                  'code': 'ORDER_NOT_ACTIVE',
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

    await expectLater(
      repository.sendOperationalMessage(
        orderId: '123',
        type: OperationalMessageType.arriving,
      ),
      throwsA(
        isA<OperationalMessageException>()
            .having(
              (error) => error.failure,
              'failure',
              OperationalMessageFailure.orderStateConflict,
            )
            .having((error) => error.statusCode, 'statusCode', 409)
            .having((error) => error.code, 'code', 'ORDER_NOT_ACTIVE'),
      ),
    );
  });

  test(
    'maps connectivity failures to a safe operational message error',
    () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
          },
        ),
      );
      final repository = ApiOrdersRepository(
        dio: dio,
        baseUrl: 'https://orders.test/api/v1',
      );

      await expectLater(
        repository.listOperationalMessages(orderId: '123'),
        throwsA(
          isA<OperationalMessageException>()
              .having(
                (error) => error.failure,
                'failure',
                OperationalMessageFailure.network,
              )
              .having(
                (error) => error.message,
                'message',
                contains('conectarnos'),
              ),
        ),
      );
    },
  );
}
