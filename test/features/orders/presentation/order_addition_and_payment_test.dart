// H07/H08: additions keep historical prices, ask for the new total and the
// cash it needs; tracking shows the pending payment and lets the customer
// settle it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/utils/currency_formatter.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';
import 'package:y4pido_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_amounts.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_item_input.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/pages/checkout_page.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_tracking_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

const _commerce = Commerce(
  id: '104',
  name: 'Comercio QA',
  category: 'General',
  deliveryMinutes: 20,
  rating: 4.5,
);

const _empanada = Product(
  id: '1011',
  commerceId: '104',
  name: 'Empanada',
  description: 'Producto de prueba',
  price: 8000,
);

const _manicure = Product(
  id: '3001',
  commerceId: '104',
  name: 'Manicura',
  description: 'Servicio de prueba',
  price: 50000,
  type: CatalogItemType.service,
);

class _Catalog implements CatalogRepository {
  const _Catalog();

  @override
  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  }) async => <ProductAvailabilityCheck>[
    for (final id in productIds.toSet())
      ProductAvailabilityCheck(
        productId: id,
        currentProduct: id == _manicure.id ? _manicure : _empanada,
      ),
  ];

  @override
  Future<List<Commerce>> listCommerces() async => const <Commerce>[_commerce];

  @override
  Future<List<Product>> listProducts({required String commerceId}) async =>
      const <Product>[_empanada];

  @override
  Future<List<Product>> listServices({required String commerceId}) async =>
      const <Product>[];
}

class _RecordingOrders extends FakeOrdersRepository {
  _RecordingOrders(List<OrderDetail> seeded)
    : super(
        artificialDelay: Duration.zero,
        seededOrders: seeded,
        productPrices: const <String, num>{'1011': 8000},
        productNames: const <String, String>{'1011': 'Empanada'},
      );

  num? acceptedTotal;
  OrderPaymentSelection? payment;
  OrderPaymentSelection? updatedPayment;

  @override
  Future<OrderCreationResult> addItemsToOrder({
    required String orderId,
    required int expectedVersion,
    required List<OrderItemInput> items,
    num? acceptedTotal,
    String? acceptedCurrency,
    OrderPaymentSelection? payment,
  }) {
    this.acceptedTotal = acceptedTotal;
    this.payment = payment;
    return super.addItemsToOrder(
      orderId: orderId,
      expectedVersion: expectedVersion,
      items: items,
      acceptedTotal: acceptedTotal,
      acceptedCurrency: acceptedCurrency,
      payment: payment,
    );
  }

  @override
  Future<OrderDetail> updateOrderPayment({
    required String orderId,
    required int expectedVersion,
    required OrderPaymentSelection payment,
  }) {
    updatedPayment = payment;
    return super.updateOrderPayment(
      orderId: orderId,
      expectedVersion: expectedVersion,
      payment: payment,
    );
  }
}

/// 2 × G. 5.000 + envío G. 7.000 = G. 17.000, paid with G. 20.000 cash.
OrderDetail _order({
  String status = 'PLACED',
  double total = 17000,
  OrderPaymentStatus paymentStatus = OrderPaymentStatus.cashCovered,
  List<OrderDetailItem>? items,
  OrderFulfillmentType fulfillmentType = OrderFulfillmentType.delivery,
}) => OrderDetail(
  id: 'o_9001',
  status: status,
  version: 1,
  fulfillmentType: fulfillmentType,
  merchantId: '104',
  merchantName: 'Comercio QA',
  currency: 'PYG',
  totalAmount: total,
  subtotal: total - 7000,
  deliveryFee: 7000,
  paymentMethod: OrderPaymentMethod.cash,
  cashAmount: 20000,
  paymentStatus: paymentStatus,
  contactPhone: '0981000000',
  addressReference: 'Portón verde',
  address: 'Calle ficticia 123',
  createdAt: DateTime.utc(2026, 10, 20, 12),
  items:
      items ??
      const <OrderDetailItem>[
        OrderDetailItem(
          productId: '1011',
          productName: 'Empanada',
          quantity: 2,
          unitPrice: 5000,
          lineTotal: 10000,
          lineId: '1',
        ),
      ],
);

List<Override> _overrides(_RecordingOrders orders) => <Override>[
  catalogRepositoryProvider.overrideWithValue(const _Catalog()),
  ordersRepositoryProvider.overrideWithValue(orders),
  currentOrderAccountIdProvider.overrideWithValue('user:201'),
  orderAttemptStoreProvider.overrideWithValue(InMemoryOrderAttemptStore()),
];

String _gs(num amount) => CurrencyFormatter.formatGuarani(amount);

/// Tracking can keep indicators running, so the clock advances in steps.
Future<void> _settle(WidgetTester tester) async {
  for (var step = 0; step < 6; step++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets(
    'H07 · adding one at G. 8.000 keeps the two at G. 5.000: new total G. 25.000',
    (tester) async {
      final orders = _RecordingOrders(<OrderDetail>[_order()]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(orders),
          child: const MaterialApp(
            home: CheckoutPage(
              commerce: _commerce,
              lines: <CheckoutLine>[
                CheckoutLine(product: _empanada, quantity: 1),
              ],
              orderIdToUpdate: 'o_9001',
              orderVersionToUpdate: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total actual del pedido'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('checkout_total_amount')))
            .data,
        _gs(25000),
      );
      // The declared G. 20.000 no longer covers G. 25.000.
      final cash = find.byKey(const ValueKey('checkout_cash_amount'));
      await tester.scrollUntilVisible(
        cash,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(cash, '30000');
      await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
      await tester.pumpAndSettle();

      expect(orders.acceptedTotal, 25000);
      expect(orders.payment?.method, OrderPaymentMethod.cash);
      expect(orders.payment?.cashAmount, 30000);
      // The fake uses timers; read it outside the simulated clock.
      final updated = (await tester.runAsync(
        () => orders.getOrderDetail(orderId: 'o_9001'),
      ))!;
      expect(
        updated.items.map((line) => '${line.quantity}x${line.unitPrice}'),
        <String>['2x5000.0', '1x8000.0'],
      );
      expect(updated.totalAmount, 25000);
    },
  );

  testWidgets('a service cannot join a product order', (tester) async {
    final orders = _RecordingOrders(<OrderDetail>[_order()]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(orders),
        child: const MaterialApp(
          home: CheckoutPage(
            commerce: _commerce,
            lines: <CheckoutLine>[
              CheckoutLine(product: _manicure, quantity: 1),
            ],
            orderIdToUpdate: 'o_9001',
            orderVersionToUpdate: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_fixed_fulfillment')),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(
      find.textContaining('Los servicios se piden por separado'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('checkout_confirm_button')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('a product cannot join a service order', (tester) async {
    final orders = _RecordingOrders(<OrderDetail>[
      _order(
        fulfillmentType: OrderFulfillmentType.pickup,
        items: const <OrderDetailItem>[
          OrderDetailItem(
            productId: '2010',
            productName: 'Manicura',
            quantity: 1,
            unitPrice: 10000,
            lineTotal: 10000,
            lineId: '1',
            itemType: 'SERVICE',
          ),
        ],
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(orders),
        child: const MaterialApp(
          home: CheckoutPage(
            commerce: _commerce,
            lines: <CheckoutLine>[
              CheckoutLine(product: _empanada, quantity: 1),
            ],
            orderIdToUpdate: 'o_9001',
            orderVersionToUpdate: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_fixed_fulfillment')),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.textContaining('Este pedido es de servicios'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('checkout_confirm_button')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'H07/H08 · tracking shows each historical line and the pending cash',
    (tester) async {
      final orders = _RecordingOrders(<OrderDetail>[
        _order(
          status: 'CONFIRMED',
          total: 25000,
          paymentStatus: OrderPaymentStatus.cashAmountPending,
          items: const <OrderDetailItem>[
            OrderDetailItem(
              productId: '1011',
              productName: 'Empanada',
              quantity: 2,
              unitPrice: 5000,
              lineTotal: 10000,
              lineId: '1',
            ),
            OrderDetailItem(
              productId: '1011',
              productName: 'Empanada',
              quantity: 1,
              unitPrice: 8000,
              lineTotal: 8000,
              lineId: '2',
            ),
          ],
        ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(orders),
          child: const MaterialApp(home: OrderTrackingPage(orderId: 'o_9001')),
        ),
      );
      await _settle(tester);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('tracking_line_2')),
        200,
        scrollable: scrollable,
      );
      expect(find.byKey(const ValueKey('tracking_line_1')), findsOneWidget);
      expect(find.text('2 x Empanada'), findsOneWidget);
      expect(find.text('1 x Empanada'), findsOneWidget);
      expect(find.text('${_gs(5000)} c/u'), findsOneWidget);
      expect(find.text('${_gs(8000)} c/u'), findsOneWidget);

      final update = find.byKey(
        const ValueKey('tracking_update_payment_button'),
      );
      await tester.scrollUntilVisible(update, 200, scrollable: scrollable);
      expect(find.text('Actualiza tu efectivo'), findsOneWidget);
      await tester.tap(update);
      await _settle(tester);

      await tester.enterText(
        find.byKey(const ValueKey('tracking_cash_amount')),
        '24000',
      );
      await tester.tap(
        find.byKey(const ValueKey('tracking_confirm_payment_button')),
      );
      await _settle(tester);
      expect(
        find.textContaining('tiene que cubrir el total de ${_gs(25000)}'),
        findsOneWidget,
      );
      expect(orders.updatedPayment, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('tracking_cash_amount')),
        '30000',
      );
      await tester.tap(
        find.byKey(const ValueKey('tracking_confirm_payment_button')),
      );
      await _settle(tester);

      expect(orders.updatedPayment?.cashAmount, 30000);
      // The fake uses timers; read it outside the simulated clock.
      final updated = (await tester.runAsync(
        () => orders.getOrderDetail(orderId: 'o_9001'),
      ))!;
      expect(updated.paymentStatus, OrderPaymentStatus.cashCovered);
      expect(
        find.byKey(const ValueKey('tracking_payment_pending')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'H09/H10 · tracking shows contact, reference and a transfer that is not "paid"',
    (tester) async {
      final orders = _RecordingOrders(<OrderDetail>[
        OrderDetail(
          id: 'o_9002',
          status: 'PLACED',
          version: 0,
          merchantId: '104',
          merchantName: 'Comercio QA',
          currency: 'PYG',
          totalAmount: 30000,
          paymentMethod: OrderPaymentMethod.transfer,
          paymentStatus: OrderPaymentStatus.transferSelected,
          contactPhone: '0991222333',
          addressReference: 'Portón verde',
          address: 'Calle ficticia 123',
          items: const <OrderDetailItem>[],
        ),
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(orders),
          child: const MaterialApp(home: OrderTrackingPage(orderId: 'o_9002')),
        ),
      );
      await _settle(tester);

      expect(find.text('Contacto: 0991222333'), findsOneWidget);
      expect(find.text('Referencia: Portón verde'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Transferencia (elegida'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('pagado'), findsNothing);
    },
  );
}
