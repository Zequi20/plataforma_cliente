import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/location/device_location_service.dart';
import 'package:y4pido_app/core/utils/currency_formatter.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';
import 'package:y4pido_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/pages/checkout_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

const _commerce = Commerce(
  id: '10',
  name: 'Comercio QA',
  category: 'General',
  deliveryMinutes: 20,
  rating: 4.5,
);

const _availableProduct = Product(
  id: '1',
  commerceId: '10',
  name: 'Producto disponible',
  description: 'Disponible para confirmar.',
  price: 12000,
);

const _outOfStockProduct = Product(
  id: '2',
  commerceId: '10',
  name: 'Producto agotado',
  description: 'Ya no tiene stock.',
  price: 9000,
  available: false,
  availabilityStatus: ProductAvailabilityStatus.outOfStock,
);

const _pausedProduct = Product(
  id: '1',
  commerceId: '10',
  name: 'Producto disponible',
  description: 'Pausado temporalmente.',
  price: 12000,
  available: false,
  availabilityStatus: ProductAvailabilityStatus.paused,
);

const _selectedProductOutOfStock = Product(
  id: '1',
  commerceId: '10',
  name: 'Producto disponible',
  description: 'Se agotó antes de confirmar.',
  price: 12000,
  available: false,
  availabilityStatus: ProductAvailabilityStatus.outOfStock,
);

class _CheckoutCatalogRepository implements CatalogRepository {
  _CheckoutCatalogRepository({required Map<String, Product?> products})
    : products = Map<String, Product?>.of(products);

  final Map<String, Product?> products;
  List<Map<String, Product?>>? availabilitySequence;
  int availabilityChecks = 0;

  @override
  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  }) async {
    final sequence = availabilitySequence;
    final currentProducts = sequence == null || sequence.isEmpty
        ? products
        : sequence[availabilityChecks < sequence.length
              ? availabilityChecks
              : sequence.length - 1];
    availabilityChecks += 1;
    return <ProductAvailabilityCheck>[
      for (final productId in productIds.toSet())
        ProductAvailabilityCheck(
          productId: productId,
          currentProduct: currentProducts[productId],
        ),
    ];
  }

  @override
  Future<List<Commerce>> listCommerces() async => const <Commerce>[_commerce];

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    return products.values
        .whereType<Product>()
        .where((product) => product.type.isProduct)
        .toList(growable: false);
  }

  @override
  Future<List<Product>> listServices({required String commerceId}) async {
    return products.values
        .whereType<Product>()
        .where((product) => product.type.isService)
        .toList(growable: false);
  }
}

class _RecordingOrdersRepository extends FakeOrdersRepository {
  _RecordingOrdersRepository() : super(artificialDelay: Duration.zero);

  int createCalls = 0;
  Map<String, Object?>? submittedPayload;
  OrderCreationException? createError;

  @override
  Future<OrderCreationResult> submitOrderCreation(
    OrderCreationAttempt attempt,
  ) async {
    createCalls += 1;
    submittedPayload = attempt.payload;
    final error = createError;
    if (error != null) throw error;
    return const OrderCreationResult(orderId: 'order-qa', status: 'CREATED');
  }
}

class _CheckoutLocationService implements DeviceLocationService {
  const _CheckoutLocationService();

  @override
  Future<DeviceLocationResult> getCurrentLocation() async {
    return DeviceLocationResult(
      latitude: -25.3,
      longitude: -57.66,
      accuracyMeters: 8,
      capturedAt: DateTime(2026, 8, 3, 10),
    );
  }
}

Future<void> _pumpCheckout(
  WidgetTester tester, {
  required CatalogRepository catalogRepository,
  required OrdersRepository ordersRepository,
  required List<CheckoutLine> lines,
  ValueChanged<List<CheckoutLine>>? onCartChanged,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        catalogRepositoryProvider.overrideWithValue(catalogRepository),
        ordersRepositoryProvider.overrideWithValue(ordersRepository),
        deviceLocationServiceProvider.overrideWithValue(
          const _CheckoutLocationService(),
        ),
        currentOrderAccountIdProvider.overrideWithValue('user:qa'),
        orderAttemptStoreProvider.overrideWithValue(
          InMemoryOrderAttemptStore(),
        ),
      ],
      child: MaterialApp(
        home: CheckoutPage(
          commerce: _commerce,
          lines: lines,
          onCartChanged: onCartChanged,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _choosePayment(WidgetTester tester) async {
  final cash = find.byKey(const ValueKey('checkout_payment_cash'));
  await tester.scrollUntilVisible(
    cash,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const ValueKey('checkout_form')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(cash);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'blocks checkout and lets the customer remove unavailable items',
    (tester) async {
      final catalog = _CheckoutCatalogRepository(
        products: const <String, Product?>{
          '1': _availableProduct,
          '2': _outOfStockProduct,
        },
      );
      final orders = _RecordingOrdersRepository();
      List<CheckoutLine>? updatedCart;
      await _pumpCheckout(
        tester,
        catalogRepository: catalog,
        ordersRepository: orders,
        lines: const <CheckoutLine>[
          CheckoutLine(product: _availableProduct, quantity: 1),
          CheckoutLine(product: _outOfStockProduct, quantity: 1),
        ],
        onCartChanged: (lines) => updatedCart = lines,
      );

      expect(find.text('Revisa tu carrito'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('checkout_unavailable_2')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Sin stock: No tiene stock en este momento. '
          'No puedes agregarlo ni comprarlo.',
        ),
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
      expect(orders.createCalls, 0);

      final removeButton = find.byKey(
        const ValueKey('checkout_remove_unavailable_2'),
      );
      tester.widget<TextButton>(removeButton).onPressed?.call();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('checkout_line_2')), findsNothing);
      expect(updatedCart?.map((line) => line.product.id), <String>['1']);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('checkout_confirm_button')),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('refreshes paused products and updates their current price', (
    tester,
  ) async {
    final catalog = _CheckoutCatalogRepository(
      products: const <String, Product?>{'1': _pausedProduct},
    );
    final orders = _RecordingOrdersRepository();
    await _pumpCheckout(
      tester,
      catalogRepository: catalog,
      ordersRepository: orders,
      lines: const <CheckoutLine>[
        CheckoutLine(product: _availableProduct, quantity: 1),
      ],
    );

    expect(
      find.text(
        'No disponible temporalmente: El comercio no lo ofrece temporalmente. '
        'No puedes agregarlo ni comprarlo.',
      ),
      findsOneWidget,
    );

    catalog.products['1'] = const Product(
      id: '1',
      commerceId: '10',
      name: 'Producto actualizado',
      description: 'Disponible otra vez.',
      price: 18000,
    );
    final refreshButton = find.byKey(
      const ValueKey('checkout_refresh_availability'),
    );
    await tester.ensureVisible(refreshButton);
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();

    expect(find.text('Disponibilidad verificada'), findsOneWidget);
    expect(find.text('1 x Producto actualizado'), findsOneWidget);
    expect(find.text(CurrencyFormatter.formatGuarani(18000)), findsWidgets);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('checkout_confirm_button')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('rechecks immediately before submit and rejects a stale cart', (
    tester,
  ) async {
    final catalog =
        _CheckoutCatalogRepository(
            products: const <String, Product?>{'1': _availableProduct},
          )
          ..availabilitySequence = const <Map<String, Product?>>[
            <String, Product?>{'1': _availableProduct},
            <String, Product?>{'1': _selectedProductOutOfStock},
          ];
    final orders = _RecordingOrdersRepository();
    await _pumpCheckout(
      tester,
      catalogRepository: catalog,
      ordersRepository: orders,
      lines: const <CheckoutLine>[
        CheckoutLine(product: _availableProduct, quantity: 1),
      ],
    );

    expect(find.text('Disponibilidad verificada'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Hay productos no disponibles'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_confirmation_content')),
      findsNothing,
    );
    expect(orders.createCalls, 0);
    expect(catalog.availabilityChecks, 2);
  });

  testWidgets(
    'replaces technical backend errors with product names and guidance',
    (tester) async {
      final catalog = _CheckoutCatalogRepository(
        products: const <String, Product?>{'1': _availableProduct},
      );
      final orders = _RecordingOrdersRepository()
        ..createError = const OrderCreationException(
          'Catalog items not available: 1',
          failure: OrderCreationFailure.unavailableProducts,
          unavailableProductIds: <String>['1'],
        );
      await _pumpCheckout(
        tester,
        catalogRepository: catalog,
        ordersRepository: orders,
        lines: const <CheckoutLine>[
          CheckoutLine(product: _availableProduct, quantity: 1),
        ],
      );

      await _choosePayment(tester);
      await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Revisa tu carrito'), findsOneWidget);
      expect(
        find.text(
          '“Producto disponible” ya no está disponible. Elimínalo del carrito o toca Actualizar disponibilidad antes de continuar.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Catalog items not available'), findsNothing);
      expect(
        find.byKey(const ValueKey('order_confirmation_content')),
        findsNothing,
      );
      expect(orders.createCalls, 1);
      expect(catalog.availabilityChecks, 3);
    },
  );
}
