// The 2026-10-19 audit probes (y4pido_repartidor/docs/auditoria-pedidos-
// 2026-10-19/cliente-reproducciones_test.dart.txt) documented defects. Each
// probe is kept here with the corrected expectation.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/utils/currency_formatter.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';
import 'package:y4pido_app/features/orders/application/order_submission_service.dart';
import 'package:y4pido_app/features/orders/data/repositories/api_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_list_page.dart';

void main() {
  group('H05 · fulfillment modes match the API contract', () {
    test(
      'PICKUP and local mean pickup only; unknown values enable nothing',
      () {
        // Audit: PICKUP was read as "both".
        expect(serviceModeFromRaw('PICKUP'), ServiceMode.local);
        expect(serviceModeFromRaw('pickup'), ServiceMode.local);
        expect(serviceModeFromRaw('local'), ServiceMode.local);
        expect(serviceModeFromRaw('DELIVERY'), ServiceMode.delivery);
        expect(serviceModeFromRaw(' both '), ServiceMode.both);
        expect(serviceModeFromRaw('domicilio'), ServiceMode.invalid);
        expect(ServiceMode.invalid.supportsDelivery, isFalse);
        expect(ServiceMode.invalid.supportsLocal, isFalse);
        // Absent stays unrestricted.
        expect(serviceModeFromRaw(null), ServiceMode.both);
      },
    );

    test('prefers the fulfillment products-svc resolved', () {
      expect(
        serviceModeFromFulfillment(<String, dynamic>{
          'mode': 'PICKUP',
          'source': 'EXPLICIT',
          'fulfillmentTypes': <String>['PICKUP'],
        }),
        ServiceMode.local,
      );
      expect(
        serviceModeFromFulfillment(<String, dynamic>{
          'mode': null,
          'source': 'INVALID',
          'fulfillmentTypes': <String>[],
        }),
        ServiceMode.invalid,
      );
    });

    // A service is always ordered as PICKUP; its mode says where it happens.
    test('reads where a service happens from mode, not fulfillmentTypes', () {
      expect(
        serviceModeFromFulfillment(<String, dynamic>{
          'mode': 'DELIVERY',
          'source': 'EXPLICIT',
          'fulfillmentTypes': <String>['PICKUP'],
        }),
        ServiceMode.delivery,
      );
      expect(ServiceMode.delivery.serviceLabel, 'En tu domicilio');
    });
  });

  test(
    'H03 · a retry after a response timeout reuses the key and body',
    () async {
      final dio = Dio();
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            if (requests.length == 1) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
            } else {
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 201,
                  headers: Headers.fromMap(<String, List<String>>{
                    'x-idempotent-replay': <String>['true'],
                  }),
                  data: <String, Object?>{
                    'id': 9001,
                    'status': 'PLACED',
                    'total': '5000',
                  },
                ),
              );
            }
          },
        ),
      );
      final service = OrderSubmissionService(
        repository: ApiOrdersRepository(
          dio: dio,
          baseUrl: 'https://orders.test/api/v1',
        ),
        store: InMemoryOrderAttemptStore(),
      );
      const payload = <String, Object?>{
        'merchantId': 101,
        'fulfillmentType': 'PICKUP',
        'currency': 'PYG',
        'items': <Object?>[
          <String, Object?>{'productId': 1, 'quantity': 1, 'unitPrice': 5000},
        ],
      };
      Future<OrderSubmissionOutcome> submit() => service.submit(
        accountId: 'user:201',
        kind: OrderCreationKind.catalog,
        payload: payload,
        summary: const OrderAttemptSummary(title: 'Comercio'),
      );

      expect(await submit(), isA<OrderSubmissionUncertain>());
      final retry = await submit();

      expect(retry, isA<OrderSubmissionCreated>());
      expect((retry as OrderSubmissionCreated).result.orderId, '9001');
      expect(
        requests[0].headers['Idempotency-Key'],
        requests[1].headers['Idempotency-Key'],
      );
      expect(requests[0].data, requests[1].data);
    },
  );

  test('H11 · the customer history follows the returned cursor', () async {
    final dio = Dio();
    final cursors = <Object?>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          cursors.add(options.queryParameters['cursor']);
          final first = cursors.length == 1;
          handler.resolve(
            Response<Object?>(
              requestOptions: options,
              statusCode: 200,
              data: <String, Object?>{
                'data': <Object?>[
                  <String, Object?>{
                    'id': first ? 9001 : 9000,
                    'status': 'PLACED',
                    'items': <Object?>[],
                  },
                ],
                'nextCursor': first ? 'v1.next' : null,
                'hasMore': first,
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

    final first = await repository.listOrdersPage(scope: OrderListScope.active);
    final second = await repository.listOrdersPage(
      scope: OrderListScope.active,
      cursor: first.nextCursor,
    );

    expect(cursors, <Object?>[null, 'v1.next']);
    expect(
      <String>[
        ...first.orders.map((o) => o.id),
        ...second.orders.map((o) => o.id),
      ],
      <String>['9001', '9000'],
    );
    expect(second.hasMore, isFalse);
  });

  test('H12 · an amount in another currency is not shown as guaraníes', () {
    expect(CurrencyFormatter.format(30000, 'PYG'), '₲ 30.000');
    expect(CurrencyFormatter.format(30000, null), '₲ 30.000');
    expect(CurrencyFormatter.format(15, 'usd'), 'USD 15,00');
    expect(CurrencyFormatter.format(15, 'USD'), isNot(contains('₲')));
  });
}
