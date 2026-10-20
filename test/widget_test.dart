import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/app/y4pido_app.dart';
import 'package:y4pido_app/core/location/device_location_service.dart';
import 'package:y4pido_app/core/utils/currency_formatter.dart';
import 'package:y4pido_app/features/auth/data/repositories/fake_auth_repository.dart';
import 'package:y4pido_app/features/auth/domain/entities/auth_session.dart';
import 'package:y4pido_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/catalog/data/repositories/fake_catalog_repository.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';
import 'package:y4pido_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/courier_location.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class _FakeDeviceLocationService implements DeviceLocationService {
  const _FakeDeviceLocationService();

  @override
  Future<DeviceLocationResult> getCurrentLocation() async {
    return DeviceLocationResult(
      latitude: -25.300000,
      longitude: -57.660000,
      accuracyMeters: 8,
      capturedAt: DateTime(2026, 1, 1, 10),
    );
  }
}

class _CourierOnlyAuthRepository extends FakeAuthRepository {
  const _CourierOnlyAuthRepository();

  @override
  String? get accessToken => null;

  @override
  Stream<AuthSession?> get sessionChanges => const Stream<AuthSession?>.empty();

  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) {
    throw const AuthRoleMismatchException(
      'Esta es la app para clientes. Tu cuenta es de repartidor; '
      'usa la app de repartidores para iniciar sesión.',
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSession?> refreshSession() async => null;

  @override
  Future<AuthSession?> restoreSession() async => null;
}

class _CatalogRepositoryWithClosedCommerce implements CatalogRepository {
  const _CatalogRepositoryWithClosedCommerce();

  static const List<Commerce> _commerces = [
    Commerce(
      id: 'c_open',
      name: 'Comercio Abierto',
      category: 'General',
      deliveryMinutes: 18,
      rating: 4.5,
    ),
    Commerce(
      id: 'c_closed',
      name: 'Comercio Cerrado',
      category: 'General',
      deliveryMinutes: 22,
      rating: 4.1,
      isOpen: false,
    ),
  ];

  static const List<Product> _products = [
    Product(
      id: 'p_hidden',
      commerceId: 'c_closed',
      name: 'Producto oculto',
      description: 'No debe mostrarse cuando el comercio está cerrado.',
      price: 12000,
    ),
  ];

  @override
  Future<List<Commerce>> listCommerces() async => _commerces;

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    return _products
        .where((product) => product.commerceId == commerceId)
        .toList(growable: false);
  }

  @override
  Future<List<Product>> listServices({required String commerceId}) async {
    return const <Product>[];
  }

  @override
  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  }) async {
    final productsById = <String, Product>{
      for (final product in _products)
        if (product.commerceId == commerceId) product.id: product,
    };
    return <ProductAvailabilityCheck>[
      for (final productId in productIds.toSet())
        ProductAvailabilityCheck(
          productId: productId,
          currentProduct: productsById[productId],
        ),
    ];
  }
}

/// The history moved from the app bar to the "Pedidos" navigation tab.
Future<void> _openOrdersTab(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Pedidos'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _chooseCashPayment(WidgetTester tester) async {
  final cash = find.byKey(const ValueKey('checkout_payment_cash'));
  await tester.scrollUntilVisible(
    cash,
    160,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(cash);
  await tester.pumpAndSettle();
}

void main() {
  // Pending order attempts live in secure storage; tests use its in-memory mock.
  setUp(() => FlutterSecureStorage.setMockInitialValues(<String, String>{}));

  testWidgets('Login -> Commerce -> Checkout -> Tracking flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Bienvenido a El Ponce'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));

    await tester.pumpAndSettle();

    expect(find.text('Inicio'), findsOneWidget);
    final homeListScrollable = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('commerce_c_pizza')),
      180,
      scrollable: homeListScrollable,
    );
    expect(find.byKey(const ValueKey('commerce_c_pizza')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('commerce_c_pizza')));
    await tester.pumpAndSettle();

    expect(find.text('Pizza Margarita'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('add_product_p_marg')));
    await tester.pumpAndSettle();

    expect(find.text('1 ítem seleccionado'), findsOneWidget);
    expect(
      find.text('Productos: ${CurrencyFormatter.formatGuarani(24.9)}'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('place_order_button')));
    await tester.pumpAndSettle();

    expect(find.text('Resumen del pedido'), findsOneWidget);
    expect(find.text('Finalizar compra'), findsOneWidget);
    expect(find.text('Checkout'), findsNothing);
    expect(find.text('Pickup'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_address')),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    final useLocationButton = find.byKey(
      const ValueKey('checkout_use_current_location_button'),
    );
    await tester.scrollUntilVisible(
      useLocationButton,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    final locationButtonWidget = tester.widget<OutlinedButton>(
      useLocationButton,
    );
    locationButtonWidget.onPressed?.call();
    await tester.pumpAndSettle();
    await _chooseCashPayment(tester);
    await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('order_confirmation_content')),
      findsOneWidget,
    );
    expect(find.text('Pedido realizado correctamente'), findsOneWidget);
    expect(find.text('Pedido #o_2000'), findsOneWidget);
    expect(find.text('Pizza Margarita'), findsOneWidget);
    expect(find.text('1 ×'), findsOneWidget);

    await tester.drag(
      find.byKey(const ValueKey('order_confirmation_content')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    expect(find.text('Entrega a domicilio'), findsOneWidget);
    expect(find.text('Recibido'), findsOneWidget);
    expect(find.text('CREATED'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('order_confirmation_tracking_button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Estado del pedido'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_tracking_content')),
      findsOneWidget,
    );
  });

  testWidgets('Login does not allow choosing a role', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ingresar como'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byKey(const ValueKey('login_email')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_password')), findsOneWidget);
  });

  testWidgets('Login explains that courier accounts need the courier app', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            const _CourierOnlyAuthRepository(),
          ),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'courier@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();

    // Shown inline under the welcome text, not in a modal dialog.
    expect(find.byKey(const ValueKey('login_error')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.text(
        'Esta es la app para clientes. Tu cuenta es de repartidor; '
        'usa la app de repartidores para iniciar sesión.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('courier_home_title')), findsNothing);
  });

  testWidgets('Checkout supports pickup flow without address', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();

    final homeListScrollable = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('commerce_c_pizza')),
      180,
      scrollable: homeListScrollable,
    );
    await tester.tap(find.byKey(const ValueKey('commerce_c_pizza')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('add_product_p_marg')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('place_order_button')));
    await tester.pumpAndSettle();

    expect(find.text('Resumen del pedido'), findsOneWidget);
    expect(find.text('Finalizar compra'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_address')),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('checkout_address')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('checkout_fulfillment_pickup')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('checkout_address')), findsNothing);
    await _chooseCashPayment(tester);
    await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
    await tester.pumpAndSettle();

    expect(find.text('Pedido #o_2000'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_confirmation_content')),
      findsOneWidget,
    );

    await tester.drag(
      find.byKey(const ValueKey('order_confirmation_content')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retiro en local'), findsOneWidget);
    expect(find.text('Dirección de entrega'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('commerce_product_list')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('order_confirmation_content')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('checkout_form')), findsNothing);
  });

  testWidgets('Open orders history and navigate to tracking page', (
    WidgetTester tester,
  ) async {
    final courierLocation = CourierLocation(
      orderId: 'o_1001',
      courierId: '501',
      latitude: -25.28646,
      longitude: -57.647,
      accuracyMeters: 8.4,
      heading: 145.2,
      speedMetersPerSecond: 6.1,
      capturedAt: DateTime(2026, 7, 11, 15, 30),
      receivedAt: DateTime(2026, 7, 11, 15, 30, 1),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(
            FakeOrdersRepository(
              // An order in delivery: a delivered one opens its receipt instead
              // of the courier map.
              seededOrders: <OrderDetail>[
                OrderDetail(
                  id: 'o_1001',
                  status: 'ASSIGNED',
                  version: 3,
                  merchantName: 'La Pizzería',
                  merchantId: 'c_pizza',
                  address: 'Av. Mariscal Lopez 123',
                  createdAt: DateTime.utc(2026, 2, 10, 20, 30),
                  totalAmount: 49.8,
                  currency: 'PYG',
                  items: const <OrderDetailItem>[
                    OrderDetailItem(
                      productId: 'p_marg',
                      productName: 'Pizza Margarita',
                      quantity: 2,
                      unitPrice: 24.9,
                      lineTotal: 49.8,
                    ),
                  ],
                ),
              ],
              seededCourierLocations: <String, CourierLocation>{
                'o_1001': courierLocation,
              },
            ),
          ),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();

    await _openOrdersTab(tester);

    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Pedidos')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('order_history_item_o_1001')),
      findsOneWidget,
    );

    final reorderButton = find.byKey(
      const ValueKey('order_history_reorder_o_1001'),
    );
    await tester.ensureVisible(reorderButton);
    await tester.tap(reorderButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('commerce_product_list')), findsOneWidget);
    expect(find.byKey(const ValueKey('place_order_button')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final historyItem = find.byKey(const ValueKey('order_history_item_o_1001'));
    // Keep the card clear of the navigation bar before tapping it.
    await tester.ensureVisible(historyItem);
    await tester.pumpAndSettle();
    await tester.tap(historyItem);
    await tester.pumpAndSettle();

    expect(find.text('Pedido #o_1001'), findsOneWidget);
    expect(find.text('Estado del pedido'), findsOneWidget);
    expect(find.text('2 x Pizza Margarita'), findsOneWidget);
    expect(
      find.text('Total: ${CurrencyFormatter.formatGuarani(49.8)}'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('courier_location_card')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ubicación del repartidor'), findsOneWidget);
    expect(find.text('Mi ubicación: Visible en el mapa'), findsOneWidget);
    final markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    final userMarker = markerLayer.markers.singleWhere(
      (marker) => marker.key == const ValueKey('user_location_marker'),
    );
    expect(userMarker.point.latitude, -25.3);
    expect(userMarker.point.longitude, -57.66);
    expect(find.textContaining('Última actualización:'), findsOneWidget);
    expect(find.textContaining('-25.286460'), findsNothing);
  });

  testWidgets('Home search page opens and shows catalog results', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('open_home_search_page_button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Buscar'), findsOneWidget);
    expect(find.byKey(const ValueKey('home_search_input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('home_search_input')),
      'pizza',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('explore_category_all')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('search_suggestion_c_pizza_p_marg')),
      findsOneWidget,
    );
  });

  testWidgets('Closed commerces are hidden from home and search', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const _CatalogRepositoryWithClosedCommerce(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('commerce_c_open')), findsOneWidget);
    expect(find.byKey(const ValueKey('commerce_c_closed')), findsNothing);
    expect(find.text('Comercio Cerrado'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('open_home_search_page_button')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('home_search_input')),
      'oculto',
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('search_suggestion_c_closed_p_hidden')),
      findsNothing,
    );
    expect(find.text('Producto oculto'), findsNothing);
  });

  testWidgets('Home commerce filters and sorting work', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
          ordersRepositoryProvider.overrideWithValue(FakeOrdersRepository()),
          deviceLocationServiceProvider.overrideWithValue(
            const _FakeDeviceLocationService(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '12345678',
    );
    // Focusing a field scrolls the form; let it settle before tapping.
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login_button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('home_commerce_filters_toggle_button')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('home_commerce_filters_toggle_button')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('home_commerce_filter_category_all')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('home_commerce_filter_delivery_upTo30')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('home_commerce_clear_filters_button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('home_commerce_sort_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrega más rápida').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('home_commerce_clear_filters_button')),
      findsOneWidget,
    );
  });

  testWidgets(
    'Tracking can add products to the same order when status allows',
    (WidgetTester tester) async {
      final seededOrders = <OrderDetail>[
        OrderDetail(
          id: 'o_5000',
          status: 'CREATED',
          version: 2,
          merchantName: 'La Pizzería',
          merchantId: 'c_pizza',
          address: 'Av. Santa Teresa 2450',
          notes: 'Sin cebolla',
          createdAt: DateTime(2026, 4, 1, 12, 10),
          totalAmount: 24.9,
          currency: 'PYG',
          items: const <OrderDetailItem>[
            OrderDetailItem(
              productId: 'p_marg',
              productName: 'Pizza Margarita',
              quantity: 1,
              unitPrice: 24.9,
              lineTotal: 24.9,
            ),
          ],
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              const FakeAuthRepository(),
            ),
            catalogRepositoryProvider.overrideWithValue(
              const FakeCatalogRepository(),
            ),
            ordersRepositoryProvider.overrideWithValue(
              FakeOrdersRepository(seededOrders: seededOrders),
            ),
            deviceLocationServiceProvider.overrideWithValue(
              const _FakeDeviceLocationService(),
            ),
          ],
          child: const Y4PidoApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        'user@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        '12345678',
      );
      // Focusing a field scrolls the form; let it settle before tapping.
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('login_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('login_button')));
      await tester.pumpAndSettle();

      await _openOrdersTab(tester);

      final historyItem = find.byKey(
        const ValueKey('order_history_item_o_5000'),
      );
      await tester.ensureVisible(historyItem);
      await tester.pumpAndSettle();
      await tester.tap(historyItem);
      await tester.pumpAndSettle();

      expect(find.text('Pedido #o_5000'), findsOneWidget);
      expect(find.text('1 x Pizza Margarita'), findsOneWidget);

      final addProductsButton = find.byKey(
        const ValueKey('tracking_add_products_button'),
      );
      await tester.scrollUntilVisible(
        addProductsButton,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(addProductsButton);
      await tester.pumpAndSettle();

      expect(find.text('La Pizzería'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('add_product_p_marg')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('place_order_button')));
      await tester.pumpAndSettle();

      expect(find.text('Agregar ítems'), findsOneWidget);
      expect(find.byKey(const ValueKey('checkout_address')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Pedido #o_5000'), findsOneWidget);
      expect(find.text('2 x Pizza Margarita'), findsOneWidget);
    },
  );
}
