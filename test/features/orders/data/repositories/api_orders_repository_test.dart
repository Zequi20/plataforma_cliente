import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/api_orders_repository.dart';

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
}
