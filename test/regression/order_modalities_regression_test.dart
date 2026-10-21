import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/app/y4pido_app.dart';
import 'package:y4pido_app/core/location/device_location_service.dart';
import 'package:y4pido_app/core/location/location_geocoding_service.dart';
import 'package:y4pido_app/features/auth/data/repositories/fake_auth_repository.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/catalog/data/repositories/fake_catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_fulfillment_type.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

class _RegressionLocationService implements DeviceLocationService {
  const _RegressionLocationService();

  @override
  Future<DeviceLocationResult> getCurrentLocation() async {
    return DeviceLocationResult(
      latitude: -25.300000,
      longitude: -57.660000,
      accuracyMeters: 6,
      capturedAt: DateTime(2026, 9, 1, 10),
    );
  }
}

class _RegressionGeocodingService implements LocationGeocodingService {
  const _RegressionGeocodingService();

  @override
  Future<String?> addressFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    return 'Av. Mariscal López, Asunción';
  }

  @override
  Future<GeocodedCoordinates?> coordinatesFromAddress(String address) async {
    return const GeocodedCoordinates(latitude: -25.3, longitude: -57.66);
  }
}

class _RecordingOrdersRepository extends FakeOrdersRepository {
  _RecordingOrdersRepository()
    : super(
        artificialDelay: Duration.zero,
        productTypes: const <String, String>{
          's_burger_combo': 'SERVICE',
          's_market_restock': 'SERVICE',
          's_pizza_class': 'SERVICE',
        },
      );

  /// Exact bodies sent to the API, one per send of an attempt.
  final List<Map<String, Object?>> submittedPayloads = <Map<String, Object?>>[];

  Map<String, Object?> get lastPayload => submittedPayloads.last;

  OrderFulfillmentType? get submittedFulfillmentType =>
      orderFulfillmentTypeFromRaw(lastPayload['fulfillmentType']?.toString());

  List<String> get submittedProductIds => <String>[
    for (final item in lastPayload['items']! as List<Object?>)
      (item! as Map<String, Object?>)['productId'].toString(),
  ];

  @override
  Future<OrderCreationResult> submitOrderCreation(
    OrderCreationAttempt attempt,
  ) {
    submittedPayloads.add(attempt.payload);
    return super.submitOrderCreation(attempt);
  }
}

Future<void> _pumpLoggedInApp(
  WidgetTester tester,
  _RecordingOrdersRepository orders,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(
          const FakeAuthRepository(artificialDelay: Duration.zero),
        ),
        catalogRepositoryProvider.overrideWithValue(
          const FakeCatalogRepository(artificialDelay: Duration.zero),
        ),
        ordersRepositoryProvider.overrideWithValue(orders),
        orderAttemptStoreProvider.overrideWithValue(
          InMemoryOrderAttemptStore(),
        ),
        deviceLocationServiceProvider.overrideWithValue(
          const _RegressionLocationService(),
        ),
        locationGeocodingServiceProvider.overrideWithValue(
          const _RegressionGeocodingService(),
        ),
      ],
      child: const Y4PidoApp(),
    ),
  );
  await tester.pumpAndSettle();

  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    'regression@example.com',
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
}

Future<void> _openCommerce(WidgetTester tester, String commerceId) async {
  final commerce = find.byKey(ValueKey('commerce_$commerceId'));
  await tester.scrollUntilVisible(
    commerce,
    180,
    scrollable: _scrollableInside(const ValueKey('home_commerce_list')),
  );
  // scrollUntilVisible stops as soon as the card enters the viewport, where
  // the bottom navigation can still cover it; align it to the top first.
  await tester.ensureVisible(commerce);
  await tester.pumpAndSettle();
  await tester.tap(commerce);
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('commerce_product_list')), findsOneWidget);
}

Future<void> _addCatalogItem(WidgetTester tester, String itemId) async {
  final addButton = find.byKey(ValueKey('add_product_$itemId'));
  await tester.scrollUntilVisible(
    addButton,
    220,
    scrollable: _scrollableInside(const ValueKey('commerce_product_list')),
  );
  tester.widget<FilledButton>(addButton).onPressed?.call();
  await tester.pumpAndSettle();
}

Future<void> _openCheckout(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('place_order_button')));
  await tester.pumpAndSettle();
  expect(find.text('Resumen del pedido'), findsOneWidget);
  expect(find.text('Disponibilidad verificada'), findsOneWidget);
}

Future<void> _confirmCheckout(WidgetTester tester) async {
  final cash = find.byKey(const ValueKey('checkout_payment_cash'));
  await tester.scrollUntilVisible(
    cash,
    180,
    scrollable: _scrollableInside(const ValueKey('checkout_form')),
  );
  await tester.pumpAndSettle();
  await tester.tap(cash);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('checkout_confirm_button')));
  await tester.pumpAndSettle();
  expect(find.text('Pedido #o_2000'), findsOneWidget);
  expect(
    find.byKey(const ValueKey('order_confirmation_content')),
    findsOneWidget,
  );
  await tester.tap(
    find.byKey(const ValueKey('order_confirmation_tracking_button')),
  );
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('order_tracking_content')), findsOneWidget);
}

Future<void> _scrollCheckoutTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: _scrollableInside(const ValueKey('checkout_form')),
  );
  await tester.pumpAndSettle();
}

/// The merchant arranges every service by phone, so the field is required.
Future<void> _enterContactPhone(WidgetTester tester) async {
  final phone = find.byKey(const ValueKey('checkout_contact_phone'));
  await _scrollCheckoutTo(tester, phone);
  await tester.enterText(phone, '0981123456');
  await tester.pumpAndSettle();
}

Future<void> _scrollCustomFormTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    220,
    scrollable: _scrollableInside(const ValueKey('custom_delivery_form')),
  );
}

Finder _scrollableInside(Key key) {
  return find
      .descendant(
        of: find.byKey(key),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      )
      .first;
}

void main() {
  group('regression de modalidades de pedido', () {
    testWidgets(
      'servicio a domicilio sale como retiro con la dirección del cliente',
      (tester) async {
        final orders = _RecordingOrdersRepository();
        await _pumpLoggedInApp(tester, orders);
        await _openCommerce(tester, 'c_burger');
        await _addCatalogItem(tester, 's_burger_combo');
        await _openCheckout(tester);
        await _scrollCheckoutTo(
          tester,
          find.byKey(const ValueKey('checkout_service_place_fixed')),
        );

        expect(find.text('¿Dónde se realiza el servicio?'), findsOneWidget);
        expect(find.text('En tu domicilio'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('checkout_fulfillment_delivery')),
          findsNothing,
        );
        await _scrollCheckoutTo(
          tester,
          find.byKey(const ValueKey('checkout_address')),
        );
        await _enterContactPhone(tester);

        await _confirmCheckout(tester);

        expect(orders.submittedFulfillmentType, OrderFulfillmentType.pickup);
        expect(orders.submittedProductIds, <String>['s_burger_combo']);
        expect(orders.lastPayload['address'], isNotNull);
        expect(orders.lastPayload.containsKey('deliveryLocation'), isTrue);
        expect(find.text('Modalidad: Servicio a domicilio'), findsOneWidget);
      },
    );

    testWidgets(
      'servicio solo en local no solicita dirección y llega a seguimiento',
      (tester) async {
        final orders = _RecordingOrdersRepository();
        await _pumpLoggedInApp(tester, orders);
        await _openCommerce(tester, 'c_market');
        await _addCatalogItem(tester, 's_market_restock');
        await _openCheckout(tester);
        await _scrollCheckoutTo(
          tester,
          find.byKey(const ValueKey('checkout_service_place_fixed')),
        );

        expect(find.text('En el local'), findsOneWidget);
        expect(find.byKey(const ValueKey('checkout_address')), findsNothing);
        await _enterContactPhone(tester);

        await _confirmCheckout(tester);

        expect(orders.submittedFulfillmentType, OrderFulfillmentType.pickup);
        expect(orders.submittedProductIds, <String>['s_market_restock']);
        expect(orders.lastPayload.containsKey('address'), isFalse);
        expect(orders.lastPayload.containsKey('deliveryLocation'), isFalse);
        expect(find.text('Modalidad: Servicio en el local'), findsOneWidget);
        expect(find.textContaining('Retir'), findsNothing);
      },
    );

    testWidgets('un servicio no se mezcla con productos: se vacía el carrito', (
      tester,
    ) async {
      final orders = _RecordingOrdersRepository();
      await _pumpLoggedInApp(tester, orders);
      await _openCommerce(tester, 'c_pizza');
      await _addCatalogItem(tester, 'p_marg');
      await _addCatalogItem(tester, 's_pizza_class');

      expect(find.text('Los servicios se piden por separado'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('commerce_replace_cart_button')),
      );
      await tester.pumpAndSettle();

      await _openCheckout(tester);
      await _scrollCheckoutTo(
        tester,
        find.byKey(const ValueKey('checkout_service_place_merchant')),
      );
      expect(
        find.byKey(const ValueKey('checkout_service_place_address')),
        findsOneWidget,
      );
      await _enterContactPhone(tester);

      await _confirmCheckout(tester);

      expect(orders.submittedFulfillmentType, OrderFulfillmentType.pickup);
      expect(orders.submittedProductIds, <String>['s_pizza_class']);
    });

    testWidgets(
      'pedido libre registra origen, destino, contacto y abre seguimiento',
      (tester) async {
        final orders = _RecordingOrdersRepository();
        await _pumpLoggedInApp(tester, orders);
        await tester.tap(
          find.byKey(const ValueKey('open_custom_delivery_button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pedido libre'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('custom_origin_name')),
          'Ferretería Central',
        );
        await tester.enterText(
          find.byKey(const ValueKey('custom_origin_address')),
          'Av. España 123',
        );
        final originLocation = find.byKey(
          const ValueKey('custom_origin_current_location'),
        );
        await _scrollCustomFormTo(tester, originLocation);
        tester.widget<TextButton>(originLocation).onPressed?.call();
        await tester.pumpAndSettle();
        expect(find.text('Seleccionar retiro'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('confirm_selected_location')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('custom_section_continue_1')),
        );
        await tester.pumpAndSettle();

        final destinationAddress = find.byKey(
          const ValueKey('custom_destination_address'),
        );
        await _scrollCustomFormTo(tester, destinationAddress);
        await tester.enterText(destinationAddress, 'Casa del cliente');
        final destinationLocation = find.byKey(
          const ValueKey('custom_destination_current_location'),
        );
        await _scrollCustomFormTo(tester, destinationLocation);
        tester.widget<TextButton>(destinationLocation).onPressed?.call();
        await tester.pumpAndSettle();
        expect(find.text('Seleccionar entrega'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('confirm_selected_location')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('custom_section_continue_2')),
        );
        await tester.pumpAndSettle();

        final productDescription = find.byKey(
          const ValueKey('custom_product_description'),
        );
        await tester.enterText(productDescription, 'Una estufa negra');
        await tester.tap(
          find.byKey(const ValueKey('custom_section_continue_3')),
        );
        await tester.pumpAndSettle();

        final phone = find.byKey(const ValueKey('custom_contact_phone'));
        await tester.enterText(phone, '+595981123456');
        final notes = find.byKey(const ValueKey('custom_notes'));
        await tester.enterText(notes, 'Llamar antes de comprar');
        final continueToReview = find.byKey(
          const ValueKey('custom_section_continue_4'),
        );
        // Keep the button above the bottom action bar before tapping.
        await tester.ensureVisible(continueToReview);
        await tester.pumpAndSettle();
        await tester.tap(continueToReview);
        await tester.pumpAndSettle();

        final cash = find.byKey(const ValueKey('custom_payment_cash'));
        await _scrollCustomFormTo(tester, cash);
        await tester.pumpAndSettle();
        await tester.tap(cash);
        await tester.pumpAndSettle();
        // F04: the estimate is visible before the request is sent.
        expect(
          find.byKey(const ValueKey('custom_delivery_estimate')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('submit_custom_delivery')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Pedido libre registrado'), findsOneWidget);
        expect(
          find.textContaining('Costo estimado de entrega'),
          findsOneWidget,
        );
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        expect(find.text('Pedido #o_2000'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('order_tracking_content')),
          findsOneWidget,
        );
        final payload = orders.lastPayload;
        final origin = payload['origin']! as Map<String, Object?>;
        final destination = payload['destination']! as Map<String, Object?>;
        expect(origin['label'], 'Ferretería Central');
        expect(payload['productDescription'], 'Una estufa negra');
        expect(destination['address'], 'Av. Mariscal López, Asunción');
        expect(payload['contactPhone'], '+595981123456');
        expect(payload['notes'], 'Llamar antes de comprar');
        expect(payload['paymentMethod'], 'CASH');
        expect(payload['currency'], 'PYG');
      },
    );
  });
}
