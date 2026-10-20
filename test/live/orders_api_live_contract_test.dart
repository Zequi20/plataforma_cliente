// Live contract check against a running orders-svc (plus auth-svc and
// products-svc) with fictitious data. Skipped unless LIVE_ORDERS_BASE_URL is
// set; it never runs against shared or production services by default.
//
//   LIVE_ORDERS_BASE_URL=http://127.0.0.1:3102/api/v1 \
//   LIVE_CUSTOMER_TOKEN=... LIVE_ADMIN_TOKEN=... LIVE_AUTH_BASE_URL=... \
//   LIVE_PRODUCTS_BASE_URL=... LIVE_MERCHANT_ID=... LIVE_BURGER_ID=... \
//   LIVE_EMPANADA_ID=... LIVE_LOCAL_SERVICE_ID=... \
//   flutter test test/live/orders_api_live_contract_test.dart
@Tags(<String>['live'])
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/application/order_submission_service.dart';
import 'package:y4pido_app/features/orders/data/order_payloads.dart';
import 'package:y4pido_app/features/orders/data/repositories/api_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/custom_delivery_request.dart';
import 'package:y4pido_app/features/orders/domain/entities/delivery_location.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_amounts.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_drafts.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_item_input.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_list_page.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';

String? _env(String name) {
  final value = Platform.environment[name]?.trim();
  return value == null || value.isEmpty ? null : value;
}

void main() {
  final baseUrl = _env('LIVE_ORDERS_BASE_URL');
  final skip = baseUrl == null
      ? 'Set LIVE_ORDERS_BASE_URL to run the live contract check.'
      : null;
  if (baseUrl != null) {
    final host = Uri.parse(baseUrl).host;
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError('Live contract checks only run against loopback hosts.');
    }
  }

  late ApiOrdersRepository repository;
  late OrderSubmissionService submissions;
  late Dio admin;
  late String merchantId;
  late String burgerId;
  late String empanadaId;
  late String localServiceId;
  var keySequence = 0;
  final runId = DateTime.now().millisecondsSinceEpoch;

  setUpAll(() {
    if (baseUrl == null) return;
    final customer = Dio()
      ..options.headers['Authorization'] =
          'Bearer ${_env('LIVE_CUSTOMER_TOKEN')}';
    repository = ApiOrdersRepository(dio: customer, baseUrl: baseUrl);
    submissions = OrderSubmissionService(
      repository: repository,
      store: InMemoryOrderAttemptStore(),
      keyFactory: () => 'live-$runId-${++keySequence}',
    );
    admin = Dio()
      ..options.headers['Authorization'] = 'Bearer ${_env('LIVE_ADMIN_TOKEN')}';
    merchantId = _env('LIVE_MERCHANT_ID')!;
    burgerId = _env('LIVE_BURGER_ID')!;
    empanadaId = _env('LIVE_EMPANADA_ID')!;
    localServiceId = _env('LIVE_LOCAL_SERVICE_ID')!;
  });

  Future<CatalogQuote> quote(
    String productId, {
    OrderFulfillmentType type = OrderFulfillmentType.delivery,
    int quantity = 1,
  }) => repository.quoteCatalogOrder(
    merchantId: merchantId,
    fulfillmentType: type,
    items: <OrderItemInput>[
      OrderItemInput(productId: productId, quantity: quantity),
    ],
  );

  Map<String, Object?> deliveryPayload(
    CatalogQuote quote, {
    OrderPaymentSelection? payment,
  }) => buildCatalogOrderPayload(
    CatalogOrderDraft(
      merchantId: merchantId,
      quote: quote,
      address: 'Calle ficticia 123',
      deliveryLocation: const DeliveryLocation(
        latitude: -25.3,
        longitude: -57.6,
      ),
      addressReference: 'Portón verde',
      contactPhone: '0991222333',
      payment:
          payment ??
          const OrderPaymentSelection(
            method: OrderPaymentMethod.cash,
            cashAmount: 50000,
          ),
      notes: 'Ensayo en vivo $runId',
    ),
  );

  Future<OrderCreationResult> create(Map<String, Object?> payload) async {
    final outcome = await submissions.submit(
      accountId: 'live:customer',
      kind: OrderCreationKind.catalog,
      payload: payload,
      summary: const OrderAttemptSummary(title: 'Comercio en vivo'),
    );
    expect(outcome, isA<OrderSubmissionCreated>());
    return (outcome as OrderSubmissionCreated).result;
  }

  Future<void> setMerchantOpen(bool isOpen) async {
    await admin.patch<Object?>(
      '${_env('LIVE_AUTH_BASE_URL')}/merchants/$merchantId',
      data: <String, Object?>{'isOpen': isOpen},
    );
  }

  test(
    'H04 · quote and creation keep G. 20.000 + envío G. 10.000 = G. 30.000',
    () async {
      final current = await quote(burgerId);
      expect(current.subtotal, 20000);
      expect(current.deliveryFee, 10000);
      expect(current.total, 30000);
      expect(current.currency, 'PYG');
      expect(current.reservesStock, isFalse);

      final created = await create(deliveryPayload(current));
      final order = await repository.getOrderDetail(orderId: created.orderId!);
      expect(order.totalAmount, 30000);
      expect(order.deliveryFee, 10000);
      expect(order.subtotal, 20000);
      expect(order.paymentStatus, OrderPaymentStatus.cashCovered);
      expect(order.changeDue, 20000);
      expect(order.contactPhone, '0991222333');
      expect(order.addressReference, 'Portón verde');
      expect(order.items.single.lineId, '1');
    },
    skip: skip,
  );

  test('H03 · resending the same attempt replays the same order', () async {
    final current = await quote(burgerId);
    final attempt = OrderCreationAttempt(
      idempotencyKey: 'live-$runId-replay',
      accountId: 'live:customer',
      kind: OrderCreationKind.catalog,
      payload: deliveryPayload(current),
      createdAt: DateTime.now().toUtc(),
      summary: const OrderAttemptSummary(title: 'Comercio en vivo'),
    );

    final first = await repository.submitOrderCreation(attempt);
    // The client "lost" the first response and sends the attempt again.
    final retry = await repository.submitOrderCreation(attempt);

    expect(first.isReplay, isFalse);
    expect(retry.isReplay, isTrue);
    expect(retry.orderId, first.orderId);
  }, skip: skip);

  test('H04 · accepting a fixed G. 7.000 fee creates nothing', () async {
    final current = await quote(burgerId);
    final stale = CatalogQuote(
      merchantId: merchantId,
      fulfillmentType: OrderFulfillmentType.delivery,
      currency: 'PYG',
      lines: current.lines,
      subtotal: 20000,
      deliveryFee: 7000,
      total: 27000,
    );
    final outcome = await submissions.submit(
      accountId: 'live:customer',
      kind: OrderCreationKind.catalog,
      payload: deliveryPayload(stale),
      summary: const OrderAttemptSummary(title: 'Comercio en vivo'),
    );

    expect(outcome, isA<OrderSubmissionRejected>());
    final error = (outcome as OrderSubmissionRejected).error;
    expect(error.failure, OrderCreationFailure.amountsChanged);
    expect(error.quote?.total, 30000);
  }, skip: skip);

  test('H06 · a closed merchant is rejected for delivery and pickup', () async {
    await setMerchantOpen(false);
    try {
      for (final type in OrderFulfillmentType.values) {
        try {
          await quote(burgerId, type: type);
          fail('Expected MERCHANT_CLOSED for $type');
        } on OrderCreationException catch (error) {
          expect(error.failure, OrderCreationFailure.merchantClosed);
          expect(error.isOutcomeUncertain, isFalse);
        }
      }
    } finally {
      await setMerchantOpen(true);
    }
  }, skip: skip);

  test(
    'H05 · a legacy local service is pickup only, with no delivery fee',
    () async {
      try {
        await quote(localServiceId);
        fail('Expected an incompatible fulfillment');
      } on OrderCreationException catch (error) {
        expect(error.failure, OrderCreationFailure.fulfillmentNotAllowed);
        expect(error.allowedFulfillmentTypes, <OrderFulfillmentType>[
          OrderFulfillmentType.pickup,
        ]);
      }
      final pickup = await quote(
        localServiceId,
        type: OrderFulfillmentType.pickup,
      );
      expect(pickup.deliveryFee, 0);
    },
    skip: skip,
  );

  test(
    'H07/H08 · adding units keeps earlier prices and asks for cash',
    () async {
      final initial = await quote(empanadaId, quantity: 2);
      final created = await create(
        deliveryPayload(
          initial,
          payment: OrderPaymentSelection(
            method: OrderPaymentMethod.cash,
            cashAmount: initial.total,
          ),
        ),
      );
      var order = await repository.getOrderDetail(orderId: created.orderId!);

      final addition = await quote(empanadaId);
      final newTotal = order.totalAmount! + addition.subtotal;
      final additionItems = <OrderItemInput>[
        OrderItemInput(
          productId: empanadaId,
          quantity: 1,
          unitPrice: addition.lineFor(empanadaId)!.unitPrice,
        ),
      ];

      try {
        await repository.addItemsToOrder(
          orderId: order.id,
          expectedVersion: order.version!,
          items: additionItems,
          acceptedTotal: newTotal + 1000,
          acceptedCurrency: 'PYG',
        );
        fail('Expected ORDER_AMOUNTS_CHANGED');
      } on OrderCreationException catch (error) {
        expect(error.failure, OrderCreationFailure.amountsChanged);
        expect(error.preview?.newTotal, newTotal);
      }

      try {
        await repository.addItemsToOrder(
          orderId: order.id,
          expectedVersion: order.version!,
          items: additionItems,
          acceptedTotal: newTotal,
        );
        fail('Expected CASH_AMOUNT_TOO_LOW');
      } on OrderCreationException catch (error) {
        expect(error.failure, OrderCreationFailure.cashAmountTooLow);
      }

      await repository.addItemsToOrder(
        orderId: order.id,
        expectedVersion: order.version!,
        items: additionItems,
        acceptedTotal: newTotal,
        payment: OrderPaymentSelection(
          method: OrderPaymentMethod.cash,
          cashAmount: newTotal + 5000,
        ),
      );
      order = await repository.getOrderDetail(orderId: order.id);
      expect(order.totalAmount, newTotal);
      expect(order.changeDue, 5000);

      // The merchant raises the price; a new unit is a new line and the
      // earlier units keep G. 5.000.
      final productsUrl = _env('LIVE_PRODUCTS_BASE_URL')!;
      await admin.patch<Object?>(
        '$productsUrl/products/$empanadaId',
        data: <String, Object?>{'price': 8000},
      );
      try {
        final repriced = await quote(empanadaId);
        expect(repriced.lineFor(empanadaId)!.unitPrice, 8000);
        final beforeTotal = order.totalAmount!;
        await repository.addItemsToOrder(
          orderId: order.id,
          expectedVersion: order.version!,
          items: <OrderItemInput>[
            OrderItemInput(productId: empanadaId, quantity: 1, unitPrice: 8000),
          ],
          acceptedTotal: beforeTotal + 8000,
          payment: OrderPaymentSelection(
            method: OrderPaymentMethod.cash,
            cashAmount: beforeTotal + 8000,
          ),
        );
      } finally {
        await admin.patch<Object?>(
          '$productsUrl/products/$empanadaId',
          data: <String, Object?>{'price': 5000},
        );
      }
      order = await repository.getOrderDetail(orderId: order.id);
      expect(
        order.items.map(
          (line) => '${line.lineId}:${line.quantity}x${line.unitPrice}',
        ),
        <String>['1:3x5000.0', '2:1x8000.0'],
      );
      // 3 × 5.000 + 1 × 8.000 + envío 10.000.
      expect(order.totalAmount, 33000);

      final transfer = await repository.updateOrderPayment(
        orderId: order.id,
        expectedVersion: order.version!,
        payment: const OrderPaymentSelection(
          method: OrderPaymentMethod.transfer,
        ),
      );
      expect(transfer.paymentStatus, OrderPaymentStatus.transferSelected);
    },
    skip: skip,
  );

  test('H11 · active orders page with a stable cursor', () async {
    final first = await repository.listOrdersPage(
      scope: OrderListScope.active,
      limit: 1,
    );
    expect(first.hasMore, isTrue);
    final second = await repository.listOrdersPage(
      scope: OrderListScope.active,
      cursor: first.nextCursor,
      limit: 1,
    );
    expect(second.orders.single.id, isNot(first.orders.single.id));
    expect(second.orders.single.merchantId, merchantId);
  }, skip: skip);

  test('F04/H12 · custom estimate before creating, PYG only', () async {
    const origin = CustomDeliveryLocation(
      label: 'Mercado ficticio',
      latitude: -25.28,
      longitude: -57.63,
    );
    const destination = CustomDeliveryLocation(
      address: 'Casa ficticia',
      latitude: -25.29,
      longitude: -57.62,
    );
    final estimate = await repository.quoteCustomOrder(
      origin: origin,
      destination: destination,
    );
    expect(estimate.currency, 'PYG');
    expect(estimate.estimatedDeliveryCost, greaterThan(0));

    const request = CustomDeliveryRequest(
      origin: origin,
      productDescription: 'Encargo ficticio',
      destination: destination,
      contactPhone: '0991222333',
    );
    final usd = await submissions.submit(
      accountId: 'live:customer',
      kind: OrderCreationKind.custom,
      payload: buildCustomOrderPayload(
        const CustomOrderDraft(request: request, currency: 'USD'),
      ),
      summary: const OrderAttemptSummary(title: 'Pedido libre'),
    );
    expect(usd, isA<OrderSubmissionRejected>());
    expect(
      (usd as OrderSubmissionRejected).error.failure,
      OrderCreationFailure.currencyNotSupported,
    );

    final created = await submissions.submit(
      accountId: 'live:customer',
      kind: OrderCreationKind.custom,
      payload: buildCustomOrderPayload(
        const CustomOrderDraft(
          request: request,
          payment: OrderPaymentSelection(
            method: OrderPaymentMethod.cash,
            cashAmount: 100000,
          ),
        ),
      ),
      summary: const OrderAttemptSummary(title: 'Pedido libre'),
    );
    expect(created, isA<OrderSubmissionCreated>());
    final order = await repository.getOrderDetail(
      orderId: (created as OrderSubmissionCreated).result.orderId!,
    );
    expect(order.priceStatus, 'PENDING');
    expect(order.paymentStatus, OrderPaymentStatus.cashAwaitingTotal);
    expect(order.changeDue, isNull);
  }, skip: skip);
}
