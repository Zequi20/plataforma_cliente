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

    await tester.tap(find.text('Producto pausado'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('product_details_availability_paused')),
      findsOneWidget,
    );
    expect(find.textContaining('pausó temporalmente'), findsOneWidget);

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
