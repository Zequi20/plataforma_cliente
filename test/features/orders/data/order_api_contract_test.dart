import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/order_payloads.dart';
import 'package:y4pido_app/features/orders/data/repositories/api_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/custom_delivery_request.dart';
import 'package:y4pido_app/features/orders/domain/entities/delivery_location.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_amounts.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_drafts.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_item_input.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_list_page.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';

/// Responses in the shape orders-svc publishes (docs/correcciones-h03-h13-f01-f05.md).
const _quoteJson = <String, Object?>{
  'merchantId': 104,
  'fulfillmentType': 'DELIVERY',
  'currency': 'PYG',
  'lines': <Object?>[
    <String, Object?>{
      'productId': 1009,
      'sku': 'SKU-1009',
      'name': 'Hamburguesa',
      'type': 'PRODUCT',
      'fulfillmentMode': 'BOTH',
      'quantity': 1,
      'unitPrice': 20000,
      'lineTotal': '20000',
    },
  ],
  'subtotal': '20000',
  'deliveryFee': '10000',
  'total': '30000',
  'stockReservation': 'NONE',
  'quotedAt': '2026-10-20T12:00:00.000Z',
};

const _orderJson = <String, Object?>{
  'id': 9001,
  'orderType': 'CATALOG',
  'fulfillmentType': 'DELIVERY',
  'status': 'PLACED',
  'merchant': <String, Object?>{'id': 104},
  'items': <Object?>[
    <String, Object?>{
      'lineId': 1,
      'productId': 1011,
      'name': 'Empanada',
      'quantity': 2,
      'unitPrice': 5000,
      'lineTotal': '10000',
      'type': 'PRODUCT',
    },
    <String, Object?>{
      'lineId': 2,
      'productId': 1011,
      'name': 'Empanada',
      'quantity': 1,
      'unitPrice': 8000,
      'lineTotal': '8000',
      'type': 'PRODUCT',
    },
  ],
  'subtotal': '18000',
  'deliveryFee': '7000',
  'total': '25000',
  'paymentMethod': 'CASH',
  'cashAmount': '20000',
  'changeDue': null,
  'paymentStatus': 'CASH_AMOUNT_PENDING',
  'currency': 'PYG',
  'address': 'Calle ficticia 123',
  'addressReference': 'Portón verde',
  'contactPhone': '0981000000',
  'priceStatus': 'CONFIRMED',
  'version': 2,
  'createdAt': '2026-10-20T12:00:00.000Z',
  'updatedAt': '2026-10-20T12:05:00.000Z',
  'estimatedDeliveryAt': '2026-10-20T12:45:00.000Z',
  'history': <Object?>[],
};

class _Api {
  _Api() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final reply = replies.isEmpty ? null : replies.removeAt(0);
          if (reply == null) {
            handler.resolve(
              Response<Object?>(requestOptions: options, statusCode: 200),
            );
            return;
          }
          reply(options, handler);
        },
      ),
    );
  }

  final Dio dio = Dio();
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<void Function(RequestOptions, RequestInterceptorHandler)> replies =
      <void Function(RequestOptions, RequestInterceptorHandler)>[];

  ApiOrdersRepository get repository =>
      ApiOrdersRepository(dio: dio, baseUrl: 'https://orders.test/api/v1');

  void ok(
    Object? data, {
    int status = 200,
    Map<String, List<String>>? headers,
  }) {
    replies.add(
      (options, handler) => handler.resolve(
        Response<Object?>(
          requestOptions: options,
          statusCode: status,
          data: data,
          headers: Headers.fromMap(headers ?? const <String, List<String>>{}),
        ),
      ),
    );
  }

  void problem(int status, Map<String, Object?> body) {
    replies.add(
      (options, handler) => handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response<Object?>(
            requestOptions: options,
            statusCode: status,
            data: body,
          ),
        ),
      ),
    );
  }

  void timeout() {
    replies.add(
      (options, handler) => handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      ),
    );
  }
}

void main() {
  group('H04 · quote and accepted amounts', () {
    test(
      'reads G. 20.000 + envío G. 10.000 = G. 30.000 without pricing locally',
      () async {
        final api = _Api()..ok(_quoteJson);

        final quote = await api.repository.quoteCatalogOrder(
          merchantId: '104',
          fulfillmentType: OrderFulfillmentType.delivery,
          items: const <OrderItemInput>[
            OrderItemInput(productId: '1009', quantity: 1, unitPrice: 15000),
          ],
        );

        expect(
          api.requests.single.path,
          'https://orders.test/api/v1/orders/quote',
        );
        expect(api.requests.single.data, <String, Object?>{
          'merchantId': 104,
          'fulfillmentType': 'DELIVERY',
          // The price the app saw is never sent as a price to quote with.
          'items': <Object?>[
            <String, Object?>{'productId': 1009, 'quantity': 1},
          ],
        });
        expect(quote.subtotal, 20000);
        expect(quote.deliveryFee, 10000);
        expect(quote.total, 30000);
        expect(quote.currency, 'PYG');
        expect(quote.reservesStock, isFalse);
        expect(quote.lineFor('1009')?.unitPrice, 20000);
      },
    );

    test('the creation body carries exactly the accepted amounts', () async {
      final api = _Api()..ok(_quoteJson);
      final quote = await api.repository.quoteCatalogOrder(
        merchantId: '104',
        fulfillmentType: OrderFulfillmentType.delivery,
        items: const <OrderItemInput>[
          OrderItemInput(productId: '1009', quantity: 1),
        ],
      );

      final payload = buildCatalogOrderPayload(
        CatalogOrderDraft(
          merchantId: '104',
          quote: quote,
          address: 'Calle ficticia 123',
          deliveryLocation: const DeliveryLocation(
            latitude: -25.3,
            longitude: -57.6,
          ),
          addressReference: ' Portón verde ',
          contactPhone: '0981000000',
          payment: const OrderPaymentSelection(
            method: OrderPaymentMethod.cash,
            cashAmount: 50000,
          ),
          notes: 'Sin cebolla',
        ),
      );

      expect(
        jsonEncode(payload),
        jsonEncode(<String, Object?>{
          'merchantId': 104,
          'fulfillmentType': 'DELIVERY',
          'currency': 'PYG',
          'items': <Object?>[
            <String, Object?>{
              'productId': 1009,
              'quantity': 1,
              'unitPrice': 20000,
            },
          ],
          'acceptedAmounts': <String, Object?>{
            'subtotal': 20000,
            'deliveryFee': 10000,
            'total': 30000,
            'currency': 'PYG',
          },
          'address': 'Calle ficticia 123',
          'deliveryLocation': <String, Object?>{
            'latitude': -25.3,
            'longitude': -57.6,
          },
          'addressReference': 'Portón verde',
          'contactPhone': '0981000000',
          'paymentMethod': 'CASH',
          'cashAmount': 50000,
          'notes': 'Sin cebolla',
        }),
      );
    });

    test('pickup sends no address, reference or fee from the app', () {
      const quote = CatalogQuote(
        merchantId: '101',
        fulfillmentType: OrderFulfillmentType.pickup,
        currency: 'PYG',
        lines: <CatalogQuoteLine>[
          CatalogQuoteLine(
            productId: '1',
            name: 'Producto',
            quantity: 1,
            unitPrice: 12000,
            lineTotal: 12000,
          ),
        ],
        subtotal: 12000,
        deliveryFee: 0,
        total: 12000,
      );
      final payload = buildCatalogOrderPayload(
        const CatalogOrderDraft(
          merchantId: '101',
          quote: quote,
          addressReference: 'No aplica',
          payment: OrderPaymentSelection(method: OrderPaymentMethod.transfer),
        ),
      );
      expect(payload.containsKey('address'), isFalse);
      expect(payload.containsKey('addressReference'), isFalse);
      expect(payload['acceptedAmounts'], containsPair('deliveryFee', 0));
      expect(payload['paymentMethod'], 'TRANSFER');
      expect(payload.containsKey('cashAmount'), isFalse);
    });

    test('409 ORDER_AMOUNTS_CHANGED returns the new quote to accept', () async {
      final api = _Api()
        ..problem(409, <String, Object?>{
          'type': 'urn:y4pido:problem:order-amounts-changed',
          'title': 'Order amounts changed',
          'status': 409,
          'code': 'ORDER_AMOUNTS_CHANGED',
          'changes': <Object?>[
            <String, Object?>{
              'field': 'total',
              'accepted': '27000',
              'current': '30000',
            },
          ],
          'quote': _quoteJson,
          'deliveryFee': 10000,
        });

      final error = await _expectCreationError(
        api.repository.submitOrderCreation(_attempt(const <String, Object?>{})),
      );
      expect(error.failure, OrderCreationFailure.amountsChanged);
      expect(error.isOutcomeUncertain, isFalse);
      expect(error.quote?.total, 30000);
    });

    test(
      'closed merchant and currency conflicts are definitive, typed failures',
      () async {
        final api = _Api()
          ..problem(409, <String, Object?>{
            'title': 'Merchant closed',
            'status': 409,
            'code': 'MERCHANT_CLOSED',
            'merchantId': 103,
          })
          ..problem(409, <String, Object?>{
            'title': 'Currency not supported',
            'status': 409,
            'code': 'CURRENCY_NOT_SUPPORTED',
            'currency': 'USD',
          });

        final closed = await _expectCreationError(
          api.repository.quoteCatalogOrder(
            merchantId: '103',
            fulfillmentType: OrderFulfillmentType.pickup,
            items: const <OrderItemInput>[
              OrderItemInput(productId: '1', quantity: 1),
            ],
          ),
        );
        expect(closed.failure, OrderCreationFailure.merchantClosed);
        expect(closed.message, contains('Tu carrito se conserva'));

        final currency = await _expectCreationError(
          api.repository.quoteCatalogOrder(
            merchantId: '104',
            fulfillmentType: OrderFulfillmentType.pickup,
            items: const <OrderItemInput>[
              OrderItemInput(productId: '1010', quantity: 1),
            ],
          ),
        );
        expect(currency.failure, OrderCreationFailure.currencyNotSupported);
        expect(currency.isOutcomeUncertain, isFalse);
      },
    );
  });

  group('H03 · creation is sent as stored', () {
    test('uses the attempt key and body and reports a replay', () async {
      final api = _Api()
        ..ok(
          _orderJson,
          status: 201,
          headers: <String, List<String>>{
            'x-idempotent-replay': <String>['true'],
          },
        );
      final attempt = _attempt(const <String, Object?>{'merchantId': 104});

      final result = await api.repository.submitOrderCreation(attempt);

      final request = api.requests.single;
      expect(request.path, 'https://orders.test/api/v1/orders');
      expect(request.headers['Idempotency-Key'], 'key-1');
      expect(request.data, attempt.payload);
      expect(result.orderId, '9001');
      expect(result.isReplay, isTrue);
    });

    test('timeout, 5xx and 409 in progress are uncertain outcomes', () async {
      final api = _Api()
        ..timeout()
        ..problem(503, <String, Object?>{'title': 'Unavailable', 'status': 503})
        ..problem(409, <String, Object?>{
          'title': 'Duplicate idempotency key',
          'status': 409,
          'detail': 'The provided Idempotency-Key is currently being processed',
        });
      final attempt = _attempt(const <String, Object?>{});

      for (final expected in <OrderCreationFailure>[
        OrderCreationFailure.network,
        OrderCreationFailure.server,
        OrderCreationFailure.inProgress,
      ]) {
        final error = await _expectCreationError(
          api.repository.submitOrderCreation(attempt),
        );
        expect(error.failure, expected);
        expect(error.isOutcomeUncertain, isTrue);
      }
    });
  });

  group('H11 · paginated lists', () {
    test('follows the opaque cursor within the requested scope', () async {
      final api = _Api()
        ..ok(<String, Object?>{
          'data': <Object?>[_orderJson],
          'nextCursor': 'v1.abc',
          'hasMore': true,
          'cursor': 9001,
        })
        ..ok(<String, Object?>{
          'data': <Object?>[],
          'nextCursor': null,
          'hasMore': false,
          'cursor': null,
        });

      final first = await api.repository.listOrdersPage(
        scope: OrderListScope.active,
      );
      final second = await api.repository.listOrdersPage(
        scope: OrderListScope.active,
        cursor: first.nextCursor,
      );

      expect(first.hasMore, isTrue);
      expect(first.nextCursor, 'v1.abc');
      expect(first.orders.single.merchantId, '104');
      expect(api.requests[0].queryParameters['scope'], 'active');
      expect(api.requests[1].queryParameters['cursor'], 'v1.abc');
      expect(second.hasMore, isFalse);
      expect(second.nextCursor, isNull);
    });
  });

  group('H07/H08/H09/H10 · order detail', () {
    test(
      'keeps lines apart by price and reads payment and contact fields',
      () async {
        final api = _Api()..ok(_orderJson);

        final order = await api.repository.getOrderDetail(orderId: '9001');

        expect(
          order.items.map(
            (line) => '${line.lineId}:${line.quantity}x${line.unitPrice}',
          ),
          <String>['1:2x5000.0', '2:1x8000.0'],
        );
        expect(order.subtotal, 18000);
        expect(order.deliveryFee, 7000);
        expect(order.totalAmount, 25000);
        expect(order.paymentMethod, OrderPaymentMethod.cash);
        expect(order.cashAmount, 20000);
        // Unknown change stays null, never 0.
        expect(order.changeDue, isNull);
        expect(order.paymentStatus, OrderPaymentStatus.cashAmountPending);
        expect(order.contactPhone, '0981000000');
        expect(order.addressReference, 'Portón verde');
      },
    );

    test('orders without the payment contract keep null fields', () async {
      final api = _Api()
        ..ok(<String, Object?>{
          'id': 7,
          'status': 'DELIVERED',
          'total': '17000',
          'items': <Object?>[
            <String, Object?>{
              'productId': 1,
              'name': 'Viejo',
              'quantity': 1,
              'unitPrice': 17000,
            },
          ],
        });

      final order = await api.repository.getOrderDetail(orderId: '7');

      expect(order.paymentStatus, isNull);
      expect(order.paymentMethod, isNull);
      expect(order.items.single.lineId, isNull);
    });
  });

  group('H07/H08 · additions and payment updates', () {
    test('sends the accepted resulting total and a new cash amount', () async {
      final api = _Api()..ok(_orderJson);

      await api.repository.addItemsToOrder(
        orderId: '9001',
        expectedVersion: 1,
        items: const <OrderItemInput>[
          OrderItemInput(productId: '1011', quantity: 1, unitPrice: 8000),
        ],
        acceptedTotal: 25000,
        acceptedCurrency: 'PYG',
        payment: const OrderPaymentSelection(
          method: OrderPaymentMethod.cash,
          cashAmount: 30000,
        ),
      );

      expect(
        api.requests.single.path,
        'https://orders.test/api/v1/orders/9001/items',
      );
      expect(api.requests.single.data, <String, Object?>{
        'expectedVersion': 1,
        'items': <Object?>[
          <String, Object?>{
            'productId': 1011,
            'quantity': 1,
            'unitPrice': 8000,
          },
        ],
        'acceptedAmounts': <String, Object?>{'total': 25000, 'currency': 'PYG'},
        'paymentMethod': 'CASH',
        'cashAmount': 30000,
      });
    });

    test('maps the addition preview and cash conflicts', () async {
      final api = _Api()
        ..problem(409, <String, Object?>{
          'title': 'Order amounts changed',
          'status': 409,
          'code': 'ORDER_AMOUNTS_CHANGED',
          'preview': <String, Object?>{
            'orderId': 9001,
            'version': 1,
            'currency': 'PYG',
            'addedLines': <Object?>[
              <String, Object?>{
                'lineId': 2,
                'productId': 1011,
                'quantity': 1,
                'unitPrice': 8000,
              },
            ],
            'subtotal': '18000',
            'deliveryFee': '7000',
            'total': '25000',
          },
          'deliveryFee': 7000,
        })
        ..problem(400, <String, Object?>{
          'title': 'Cash amount too low',
          'status': 400,
          'code': 'CASH_AMOUNT_TOO_LOW',
          'total': '25000',
        });

      final changed = await _expectCreationError(
        api.repository.addItemsToOrder(
          orderId: '9001',
          expectedVersion: 1,
          items: const <OrderItemInput>[
            OrderItemInput(productId: '1011', quantity: 1),
          ],
          acceptedTotal: 31000,
        ),
      );
      expect(changed.failure, OrderCreationFailure.amountsChanged);
      expect(changed.preview?.newTotal, 25000);
      expect(changed.preview?.previousTotal, 17000);

      final cash = await _expectCreationError(
        api.repository.addItemsToOrder(
          orderId: '9001',
          expectedVersion: 1,
          items: const <OrderItemInput>[
            OrderItemInput(productId: '1011', quantity: 1),
          ],
        ),
      );
      expect(cash.failure, OrderCreationFailure.cashAmountTooLow);
      expect(cash.requiredTotal, 25000);
    });

    test('updates the payment with PATCH /orders/{id}/payment', () async {
      final api = _Api()
        ..ok(<String, Object?>{
          ..._orderJson,
          'cashAmount': '30000',
          'changeDue': '5000',
          'paymentStatus': 'CASH_COVERED',
          'version': 3,
        });

      final order = await api.repository.updateOrderPayment(
        orderId: '9001',
        expectedVersion: 2,
        payment: const OrderPaymentSelection(
          method: OrderPaymentMethod.cash,
          cashAmount: 30000,
        ),
      );

      expect(api.requests.single.method, 'PATCH');
      expect(
        api.requests.single.path,
        'https://orders.test/api/v1/orders/9001/payment',
      );
      expect(api.requests.single.data, <String, Object?>{
        'expectedVersion': 2,
        'paymentMethod': 'CASH',
        'cashAmount': 30000,
      });
      expect(order.paymentStatus, OrderPaymentStatus.cashCovered);
      expect(order.changeDue, 5000);
    });
  });

  group('F04 · custom order estimate', () {
    test('quotes the delivery before creating the order', () async {
      final api = _Api()
        ..ok(<String, Object?>{
          'distanceKm': 3.2,
          'estimatedDeliveryCost': 13000,
          'currency': 'PYG',
        });

      final estimate = await api.repository.quoteCustomOrder(
        origin: const CustomDeliveryLocation(latitude: -25.3, longitude: -57.6),
        destination: const CustomDeliveryLocation(
          latitude: -25.31,
          longitude: -57.61,
        ),
      );

      expect(
        api.requests.single.path,
        'https://orders.test/api/v1/orders/custom/quote',
      );
      expect(estimate.estimatedDeliveryCost, 13000);
      expect(estimate.currency, 'PYG');
    });
  });
}

OrderCreationAttempt _attempt(Map<String, Object?> payload) =>
    OrderCreationAttempt(
      idempotencyKey: 'key-1',
      accountId: 'user:201',
      kind: OrderCreationKind.catalog,
      payload: payload,
      createdAt: DateTime.utc(2026, 10, 20, 12),
      summary: const OrderAttemptSummary(title: 'Comercio'),
    );

Future<OrderCreationException> _expectCreationError(
  Future<Object?> call,
) async {
  try {
    await call;
  } on OrderCreationException catch (error) {
    return error;
  }
  fail('Expected an OrderCreationException');
}
