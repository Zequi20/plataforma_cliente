import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';
import 'package:y4pido_app/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/pages/commerce_page.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';

class _AvailabilityCatalogRepository implements CatalogRepository {
  const _AvailabilityCatalogRepository();

  static const products = <Product>[
    Product(
      id: 'active',
      commerceId: 'commerce',
      name: 'Producto activo',
      description: 'Se puede comprar.',
      price: 1000,
      sku: 'SKU-ACTIVE',
      category: 'Categoría de prueba',
    ),
    Product(
      id: 'paused',
      commerceId: 'commerce',
      name: 'Producto pausado',
      description: 'Pausa temporal.',
      price: 2000,
      available: false,
      availabilityStatus: ProductAvailabilityStatus.paused,
    ),
    Product(
      id: 'out_of_stock',
      commerceId: 'commerce',
      name: 'Producto agotado',
      description: 'Sin existencias.',
      price: 3000,
      available: false,
      availabilityStatus: ProductAvailabilityStatus.outOfStock,
    ),
    Product(
      id: 'inactive',
      commerceId: 'commerce',
      name: 'Producto inactivo',
      description: 'No debe aparecer.',
      price: 4000,
      available: false,
      availabilityStatus: ProductAvailabilityStatus.inactive,
    ),
  ];

  @override
  Future<List<Commerce>> listCommerces() async => const <Commerce>[];

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    return products;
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
    return <ProductAvailabilityCheck>[
      for (final productId in productIds)
        ProductAvailabilityCheck(
          productId: productId,
          currentProduct: products
              .where((product) => product.id == productId)
              .firstOrNull,
        ),
    ];
  }
}

class _MutableAvailabilityCatalogRepository implements CatalogRepository {
  Product product = const Product(
    id: 'changing',
    commerceId: 'commerce',
    name: 'Producto cambiante',
    description: 'Puede cambiar de estado.',
    price: 5000,
  );

  @override
  Future<List<Commerce>> listCommerces() async => const <Commerce>[];

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    return <Product>[product];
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
    return <ProductAvailabilityCheck>[
      for (final productId in productIds)
        ProductAvailabilityCheck(
          productId: productId,
          currentProduct: productId == product.id ? product : null,
        ),
    ];
  }
}

void main() {
  const commerce = Commerce(
    id: 'commerce',
    name: 'Comercio',
    category: 'General',
    deliveryMinutes: 20,
    rating: 4.5,
  );

  testWidgets('catalog and detail represent availability consistently', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(
            const _AvailabilityCatalogRepository(),
          ),
        ],
        child: const MaterialApp(home: CommercePage(commerce: commerce)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Producto activo'), findsOneWidget);
    expect(find.text('Producto pausado'), findsOneWidget);
    expect(find.text('Producto inactivo'), findsNothing);
    expect(find.byKey(const ValueKey('availability_active')), findsOneWidget);
    expect(find.byKey(const ValueKey('availability_paused')), findsOneWidget);

    final pausedButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('unavailable_product_paused')),
    );
    expect(pausedButton.onPressed, isNull);

    await tester.scrollUntilVisible(
      find.text('Producto pausado'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(
      find.byKey(const ValueKey('commerce_product_list')),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Producto pausado'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('product_details_availability_paused')),
      findsOneWidget,
    );
    expect(find.textContaining('no lo ofrece temporalmente'), findsOneWidget);

    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Producto agotado'),
      180,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Producto agotado'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('availability_out_of_stock')),
      findsOneWidget,
    );
    final outOfStockButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('unavailable_product_out_of_stock')),
    );
    expect(outOfStockButton.onPressed, isNull);
  });

  testWidgets('add-to-cart action is prominent, explicit, and easy to tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(
            const _AvailabilityCatalogRepository(),
          ),
        ],
        child: const MaterialApp(home: CommercePage(commerce: commerce)),
      ),
    );
    await tester.pumpAndSettle();

    final addButtonFinder = find.byKey(const ValueKey('add_product_active'));
    final addButton = tester.widget<FilledButton>(addButtonFinder);
    final buttonSize = tester.getSize(addButtonFinder);

    expect(
      find.descendant(
        of: addButtonFinder,
        matching: find.text('Agregar al carrito'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: addButtonFinder,
        matching: find.byIcon(Icons.add_shopping_cart_rounded),
      ),
      findsOneWidget,
    );
    expect(addButton.onPressed, isNotNull);
    expect(buttonSize.height, greaterThanOrEqualTo(52));
    expect(buttonSize.width, greaterThanOrEqualTo(240));

    await tester.tap(addButtonFinder);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    final quantitySelector = find.byKey(
      const ValueKey('quantity_product_active'),
    );
    expect(find.text('1 en el carrito'), findsOneWidget);
    expect(tester.getSize(quantitySelector).height, greaterThanOrEqualTo(18));
    expect(
      tester
          .getSize(find.byKey(const ValueKey('decrease_product_active')))
          .height,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('increase_product_active')))
          .height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('tapping outside the cart action opens product details', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(
            const _AvailabilityCatalogRepository(),
          ),
        ],
        child: const MaterialApp(home: CommercePage(commerce: commerce)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('product_card_active')), findsOneWidget);

    await tester.tap(find.text('Se puede comprar.'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(
      dialog.insetPadding,
      const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    );
    final dialogContent = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialogContent, matching: find.text('Descripción')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialogContent,
        matching: find.text('Se puede comprar.'),
      ),
      findsOneWidget,
    );
    for (final expectedText in const <String>[
      'Categoría',
      'Categoría de prueba',
      'Modalidad del servicio',
      '-',
    ]) {
      expect(
        find.descendant(of: dialogContent, matching: find.text(expectedText)),
        findsOneWidget,
      );
    }
    for (final technicalText in const <String>[
      'ID',
      'Commerce ID',
      'SKU',
      'SKU-ACTIVE',
    ]) {
      expect(
        find.descendant(of: dialogContent, matching: find.text(technicalText)),
        findsNothing,
      );
    }
  });

  testWidgets('add-to-cart action remains readable with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(
            const _AvailabilityCatalogRepository(),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) {
            final mediaQuery = MediaQuery.of(context);
            return MediaQuery(
              data: mediaQuery.copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            );
          },
          home: const CommercePage(commerce: commerce),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final addButtonFinder = find.byKey(const ValueKey('add_product_active'));
    expect(find.text('Agregar al carrito'), findsOneWidget);
    expect(tester.getSize(addButtonFinder).height, greaterThanOrEqualTo(52));
    final layoutException = tester.takeException();
    expect(
      layoutException,
      isNull,
      reason: layoutException is FlutterError
          ? layoutException.toStringDeep()
          : '$layoutException',
    );
  });

  testWidgets(
    'cart keeps a changed item visible so the customer can remove it',
    (tester) async {
      final repository = _MutableAvailabilityCatalogRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [catalogRepositoryProvider.overrideWithValue(repository)],
          child: const MaterialApp(home: CommercePage(commerce: commerce)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('add_product_changing')));
      await tester.pumpAndSettle();
      expect(find.text('1 ítem seleccionado'), findsOneWidget);

      repository.product = const Product(
        id: 'changing',
        commerceId: 'commerce',
        name: 'Producto cambiante',
        description: 'Pausado por el comercio.',
        price: 5000,
        available: false,
        availabilityStatus: ProductAvailabilityStatus.paused,
      );
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();

      expect(
        find.text('1 ítem seleccionado · 1 no disponible'),
        findsOneWidget,
      );
      expect(find.text('Revisar carrito'), findsOneWidget);

      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('remove_unavailable_product_changing')),
          )
          .onPressed
          ?.call();
      await tester.pumpAndSettle();

      expect(find.textContaining('ítem seleccionado'), findsNothing);
      expect(find.byKey(const ValueKey('place_order_button')), findsNothing);
    },
  );
}
