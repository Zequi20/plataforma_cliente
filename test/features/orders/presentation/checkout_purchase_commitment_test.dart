// H03/H04/H05/H06/H08/H09/H10 in the checkout screen. Each scenario was
// a defect in the 2026-10-19 audit; these tests assert the corrected flow.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/location/device_location_service.dart';
import 'package:y4pido_app/core/utils/currency_formatter.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_user.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';
import 'package:y4pido_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_amounts.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_item_input.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/pages/checkout_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

const _commerce = Commerce(
  id: '104',
  name: 'Comercio QA',
  category: 'General',
  deliveryMinutes: 20,
  rating: 4.5,
);

const _burger = Product(
  id: '1009',
  commerceId: '104',
  name: 'Hamburguesa',
  description: 'Producto de prueba',
  // The catalog shows an older price; the order must use the quote.
  price: 18000,
);

const _pickupOnlyProduct = Product(
  id: '2001',
  commerceId: '104',
  name: 'Torta para retirar',
  description: 'Solo retiro',
  price: 30000,
  serviceMode: ServiceMode.local,
);

const _deliveryOnlyService = Product(
  id: '2002',
  commerceId: '104',
  name: 'Lavado a domicilio',
  description: 'Solo a domicilio',
  price: 40000,
  type: CatalogItemType.service,
  serviceMode: ServiceMode.delivery,
);

const _haircut = Product(
  id: '2003',
  commerceId: '104',
  name: 'Corte de cabello',
  description: 'En el local o a domicilio',
  price: 50000,
  type: CatalogItemType.service,
);

class _Catalog implements CatalogRepository {
  const _Catalog(this.products);

  final List<Product> products;

  @override
  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  }) async => <ProductAvailabilityCheck>[
    for (final id in productIds.toSet())
      ProductAvailabilityCheck(
        productId: id,
        currentProduct: products.where((p) => p.id == id).firstOrNull,
      ),
  ];

  @override
  Future<List<Commerce>> listCommerces() async => const <Commerce>[_commerce];

  @override
  Future<List<Product>> listProducts({required String commerceId}) async =>
      products;

  @override
  Future<List<Product>> listServices({required String commerceId}) async =>
      const <Product>[];
}

/// Orders API double with scripted quotes (the server's prices), recorded
/// submissions and replays per idempotency key.
class _ScriptedOrders extends FakeOrdersRepository {
  _ScriptedOrders({List<CatalogQuote>? quotes})
    : _quotes = quotes ?? <CatalogQuote>[_quote(20000, 10000)],
      super(artificialDelay: Duration.zero);

  final List<CatalogQuote> _quotes;
  int quoteCalls = 0;
  final List<OrderCreationAttempt> submissions = <OrderCreationAttempt>[];
  OrderCreationException? submitError;
  bool loseNextResponse = false;

  @override
  Future<CatalogQuote> quoteCatalogOrder({
    required String merchantId,
    required OrderFulfillmentType fulfillmentType,
    required List<OrderItemInput> items,
  }) async {
    final quote =
        _quotes[quoteCalls < _quotes.length ? quoteCalls : _quotes.length - 1];
    quoteCalls += 1;
    if (fulfillmentType == OrderFulfillmentType.pickup) {
      return _quote(
        quote.subtotal,
        0,
        fulfillment: OrderFulfillmentType.pickup,
      );
    }
    return quote;
  }

  @override
  Future<OrderCreationResult> submitOrderCreation(
    OrderCreationAttempt attempt,
  ) async {
    submissions.add(attempt);
    final error = submitError;
    if (error != null) {
      submitError = null;
      throw error;
    }
    final result = await super.submitOrderCreation(attempt);
    if (loseNextResponse) {
      loseNextResponse = false;
      throw const OrderCreationException(
        'No pudimos confirmar si tu pedido se creó.',
        failure: OrderCreationFailure.network,
      );
    }
    return result;
  }

  Map<String, Object?> get lastPayload => submissions.last.payload;

  Set<String> get keys =>
      submissions.map((attempt) => attempt.idempotencyKey).toSet();
}

CatalogQuote _quote(
  num unitPrice,
  num fee, {
  OrderFulfillmentType fulfillment = OrderFulfillmentType.delivery,
}) => CatalogQuote(
  merchantId: '104',
  fulfillmentType: fulfillment,
  currency: 'PYG',
  lines: <CatalogQuoteLine>[
    CatalogQuoteLine(
      productId: '1009',
      name: 'Hamburguesa',
      quantity: 1,
      unitPrice: unitPrice,
      lineTotal: unitPrice,
    ),
  ],
  subtotal: unitPrice,
  deliveryFee: fee,
  total: unitPrice + fee,
);

class _SignedIn extends AuthViewModel {
  @override
  AuthState build() => const AuthState(
    user: AppUser(
      id: '201',
      email: 'cliente@example.com',
      role: AppRole.customer,
      phone: '0981111111',
    ),
    accessToken: 'token',
  );
}

class _Location implements DeviceLocationService {
  const _Location();

  @override
  Future<DeviceLocationResult> getCurrentLocation() async =>
      DeviceLocationResult(
        latitude: -25.3,
        longitude: -57.66,
        accuracyMeters: 8,
        capturedAt: DateTime(2026, 10, 20, 10),
      );
}

Future<void> _pump(
  WidgetTester tester, {
  required _ScriptedOrders orders,
  List<CheckoutLine> lines = const <CheckoutLine>[
    CheckoutLine(product: _burger, quantity: 1),
  ],
  OrderAttemptStore? store,
  String accountId = 'user:201',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      // A fresh scope per account: another account starts from scratch.
      key: ValueKey(accountId),
      overrides: <Override>[
        catalogRepositoryProvider.overrideWithValue(
          const _Catalog(<Product>[
            _burger,
            _pickupOnlyProduct,
            _deliveryOnlyService,
            _haircut,
          ]),
        ),
        ordersRepositoryProvider.overrideWithValue(orders),
        deviceLocationServiceProvider.overrideWithValue(const _Location()),
        authViewModelProvider.overrideWith(_SignedIn.new),
        currentOrderAccountIdProvider.overrideWithValue(accountId),
        orderAttemptStoreProvider.overrideWithValue(
          store ?? InMemoryOrderAttemptStore(),
        ),
      ],
      child: MaterialApp(
        home: CheckoutPage(commerce: _commerce, lines: lines),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _formScrollable() => find
    .descendant(
      of: find.byKey(const ValueKey('checkout_form')),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _formScrollable());
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, OrderPaymentMethod method) async {
  final option = find.byKey(ValueKey('checkout_payment_${method.name}'));
  await _scrollTo(tester, option);
  await tester.tap(option);
  await tester.pumpAndSettle();
}

/// The confirm button keeps its progress indicator while a dialog is open,
/// so this pumps frames instead of waiting for the screen to settle.
Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _closeDialog(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

String _gs(num amount) => CurrencyFormatter.formatGuarani(amount);

void main() {
  testWidgets(
    'H04 · shows and accepts G. 20.000 + envío G. 10.000 = G. 30.000',
    (tester) async {
      final orders = _ScriptedOrders();
      await _pump(tester, orders: orders);

      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('checkout_total_amount')))
            .data,
        _gs(30000),
      );
      expect(find.text(_gs(7000)), findsNothing);
      expect(find.text(_gs(10000)), findsOneWidget);

      await _choose(tester, OrderPaymentMethod.transfer);
      await _confirm(tester);
      await tester.pumpAndSettle();

      expect(orders.submissions, hasLength(1));
      expect(orders.lastPayload['acceptedAmounts'], <String, Object?>{
        'subtotal': 20000,
        'deliveryFee': 10000,
        'total': 30000,
        'currency': 'PYG',
      });
      expect(orders.lastPayload['items'], <Object?>[
        <String, Object?>{'productId': 1009, 'quantity': 1, 'unitPrice': 20000},
      ]);
      expect(orders.lastPayload['paymentMethod'], 'TRANSFER');
      expect(orders.lastPayload.containsKey('cashAmount'), isFalse);
      expect(find.byKey(const ValueKey('checkout_form')), findsNothing);
    },
  );

  testWidgets(
    'H04 · a fee change before confirming is shown and accepted again',
    (tester) async {
      final orders = _ScriptedOrders(
        quotes: <CatalogQuote>[_quote(20000, 10000), _quote(20000, 12000)],
      );
      await _pump(tester, orders: orders);
      await _choose(tester, OrderPaymentMethod.transfer);

      await _confirm(tester);

      expect(find.text('Los importes cambiaron'), findsOneWidget);
      expect(orders.submissions, isEmpty);
      await tester.tap(find.text('Revisar'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('checkout_total_amount')))
            .data,
        _gs(32000),
      );

      await _confirm(tester);
      expect(orders.submissions, hasLength(1));
      expect(
        (orders.lastPayload['acceptedAmounts']!
            as Map<String, Object?>)['total'],
        32000,
      );
    },
  );

  testWidgets('H06 · a merchant that closes during checkout keeps the cart', (
    tester,
  ) async {
    final orders = _ScriptedOrders()
      ..submitError = const OrderCreationException(
        'El comercio no está recibiendo pedidos en este momento. Tu carrito se conserva.',
        failure: OrderCreationFailure.merchantClosed,
        statusCode: 409,
        code: 'MERCHANT_CLOSED',
      );
    await _pump(tester, orders: orders);
    await _choose(tester, OrderPaymentMethod.cash);

    await _confirm(tester);

    expect(find.text('El comercio está cerrado'), findsOneWidget);
    await _closeDialog(tester, 'Aceptar');
    final line = find.byKey(const ValueKey('checkout_line_1009'));
    await tester.scrollUntilVisible(line, -200, scrollable: _formScrollable());
    expect(line, findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_confirmation_content')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('pending_order_attempt')), findsNothing);
  });

  testWidgets('H05 · a pickup-only product disables delivery like a service', (
    tester,
  ) async {
    await _pump(
      tester,
      orders: _ScriptedOrders(),
      lines: const <CheckoutLine>[
        CheckoutLine(product: _pickupOnlyProduct, quantity: 1),
      ],
    );
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('checkout_fulfillment_delivery')),
    );

    expect(
      find.text('Algunos ítems solo están disponibles con retiro en local.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('checkout_address')), findsNothing);
  });

  testWidgets(
    'H05 · a service goes as pickup at the place the customer picks',
    (tester) async {
      final orders = _ScriptedOrders();
      await _pump(
        tester,
        orders: orders,
        lines: const <CheckoutLine>[
          CheckoutLine(product: _haircut, quantity: 1),
        ],
      );
      await _scrollTo(
        tester,
        find.byKey(const ValueKey('checkout_service_place_merchant')),
      );

      expect(
        find.byKey(const ValueKey('checkout_fulfillment_delivery')),
        findsNothing,
      );
      expect(find.textContaining('Por ahora'), findsNothing);
      expect(find.byKey(const ValueKey('checkout_address')), findsNothing);
      expect(find.byKey(const ValueKey('checkout_delivery_fee')), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('checkout_service_place_address')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('checkout_address')), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('checkout_service_place_merchant')),
      );
      await tester.pumpAndSettle();

      await _choose(tester, OrderPaymentMethod.transfer);
      await _confirm(tester);
      await tester.pumpAndSettle();

      expect(orders.lastPayload['fulfillmentType'], 'PICKUP');
      expect(orders.lastPayload.containsKey('address'), isFalse);
      expect(
        orders.lastPayload['notes'],
        'Preferencia horaria: Lo antes posible.',
      );
    },
  );

  testWidgets(
    'H05 · a service at the customer address is pickup with the address',
    (tester) async {
      final orders = _ScriptedOrders();
      await _pump(
        tester,
        orders: orders,
        lines: const <CheckoutLine>[
          CheckoutLine(product: _deliveryOnlyService, quantity: 1),
        ],
      );

      await _scrollTo(
        tester,
        find.byKey(const ValueKey('checkout_service_place_fixed')),
      );
      expect(find.text('En tu domicilio'), findsOneWidget);
      await _scrollTo(tester, find.byKey(const ValueKey('checkout_address')));

      await _choose(tester, OrderPaymentMethod.transfer);
      await _confirm(tester);
      await tester.pumpAndSettle();

      expect(orders.lastPayload['fulfillmentType'], 'PICKUP');
      expect(orders.lastPayload['address'], 'GPS -25.300000, -57.660000');
      expect(orders.lastPayload['deliveryLocation'], <String, Object?>{
        'latitude': -25.3,
        'longitude': -57.66,
      });
    },
  );

  testWidgets('H05 · a service needs a phone to be arranged', (tester) async {
    final orders = _ScriptedOrders();
    await _pump(
      tester,
      orders: orders,
      lines: const <CheckoutLine>[CheckoutLine(product: _haircut, quantity: 1)],
    );
    final phone = find.byKey(const ValueKey('checkout_contact_phone'));
    await _scrollTo(tester, phone);
    await tester.enterText(phone, '');
    await _choose(tester, OrderPaymentMethod.transfer);
    await _confirm(tester);
    await tester.pumpAndSettle();

    expect(orders.submissions, isEmpty);
    await _scrollTo(tester, phone);
    expect(
      find.text('Ingresa un teléfono para coordinar el servicio.'),
      findsOneWidget,
    );
  });

  testWidgets('H05 · services and products are ordered separately', (
    tester,
  ) async {
    await _pump(
      tester,
      orders: _ScriptedOrders(),
      lines: const <CheckoutLine>[
        CheckoutLine(product: _pickupOnlyProduct, quantity: 1),
        CheckoutLine(product: _deliveryOnlyService, quantity: 1),
      ],
    );
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('checkout_separate_services')),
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

  testWidgets('H08/H09 · declared cash must cover the quoted total', (
    tester,
  ) async {
    final orders = _ScriptedOrders();
    await _pump(tester, orders: orders);
    await _choose(tester, OrderPaymentMethod.cash);

    final cash = find.byKey(const ValueKey('checkout_cash_amount'));
    await _scrollTo(tester, cash);
    await tester.enterText(cash, '25000');
    await _confirm(tester);
    await _scrollTo(tester, cash);
    expect(
      find.textContaining('tiene que cubrir el total de ${_gs(30000)}'),
      findsOneWidget,
    );
    expect(orders.submissions, isEmpty);

    await tester.enterText(cash, '50000');
    await tester.pumpAndSettle();
    expect(find.text('Vuelto estimado: ${_gs(20000)}'), findsOneWidget);
    await _confirm(tester);

    expect(orders.lastPayload['paymentMethod'], 'CASH');
    expect(orders.lastPayload['cashAmount'], 50000);
  });

  testWidgets(
    'H10 · the contact typed for the order prevails over the profile',
    (tester) async {
      final orders = _ScriptedOrders();
      await _pump(tester, orders: orders);

      // The reference sits in the address card, above the contact card.
      final reference = find.byKey(
        const ValueKey('checkout_address_reference'),
      );
      await _scrollTo(tester, reference);
      await tester.enterText(reference, 'Portón verde');
      final phone = find.byKey(const ValueKey('checkout_contact_phone'));
      await _scrollTo(tester, phone);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: phone, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        '0981111111',
      );
      await tester.enterText(phone, '0991222333');
      await _choose(tester, OrderPaymentMethod.transfer);
      await _confirm(tester);

      expect(orders.lastPayload['contactPhone'], '0991222333');
      expect(orders.lastPayload['addressReference'], 'Portón verde');
    },
  );

  testWidgets(
    'H03 · a lost response is verified with the same order, not a second one',
    (tester) async {
      final orders = _ScriptedOrders()..loseNextResponse = true;
      await _pump(tester, orders: orders);
      await _choose(tester, OrderPaymentMethod.transfer);

      await _confirm(tester);
      expect(find.text('No pudimos confirmar tu pedido'), findsOneWidget);
      await _closeDialog(tester, 'Aceptar');

      final pendingCard = find.byKey(const ValueKey('pending_order_attempt'));
      await tester.scrollUntilVisible(
        pendingCard,
        -200,
        scrollable: _formScrollable(),
      );
      expect(pendingCard, findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('checkout_confirm_button')),
            )
            .onPressed,
        isNull,
      );

      await tester.ensureVisible(
        find.byKey(const ValueKey('pending_order_attempt_verify')),
      );
      await tester.tap(
        find.byKey(const ValueKey('pending_order_attempt_verify')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tu pedido anterior está confirmado'), findsOneWidget);
      expect(find.textContaining('#o_2000'), findsOneWidget);
      expect(orders.submissions, hasLength(2));
      expect(orders.keys, hasLength(1));
      expect(
        canonicalOrderPayload(orders.submissions[0].payload),
        canonicalOrderPayload(orders.submissions[1].payload),
      );
    },
  );

  testWidgets(
    'H03 · an attempt left by a previous session blocks a new purchase '
    'only for its own account',
    (tester) async {
      final store = InMemoryOrderAttemptStore();
      await store.write(
        OrderCreationAttempt(
          idempotencyKey: 'stored-key',
          accountId: 'user:201',
          kind: OrderCreationKind.catalog,
          payload: const <String, Object?>{'merchantId': 104},
          createdAt: DateTime.now().toUtc(),
          summary: const OrderAttemptSummary(
            title: 'Comercio QA',
            totalAmount: 30000,
            currency: 'PYG',
          ),
        ),
      );

      await _pump(tester, orders: _ScriptedOrders(), store: store);
      expect(
        find.byKey(const ValueKey('pending_order_attempt')),
        findsOneWidget,
      );
      expect(find.text('Verifica el pedido anterior'), findsOneWidget);

      await _pump(
        tester,
        orders: _ScriptedOrders(),
        store: store,
        accountId: 'user:999',
      );
      expect(find.byKey(const ValueKey('pending_order_attempt')), findsNothing);
    },
  );
}
