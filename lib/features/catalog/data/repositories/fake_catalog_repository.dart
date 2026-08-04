import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';

class FakeCatalogRepository implements CatalogRepository {
  const FakeCatalogRepository({
    this.artificialDelay = const Duration(milliseconds: 450),
  });

  final Duration artificialDelay;

  static const List<Commerce> _commerces = [
    Commerce(
      id: 'c_pizza',
      name: 'La Pizzería',
      category: 'Pizzas',
      deliveryMinutes: 35,
      rating: 4.6,
    ),
    Commerce(
      id: 'c_burger',
      name: 'Burger House',
      category: 'Hamburguesas',
      deliveryMinutes: 28,
      rating: 4.4,
    ),
    Commerce(
      id: 'c_market',
      name: 'Mini Market 24/7',
      category: 'Abarrotes',
      deliveryMinutes: 22,
      rating: 4.2,
    ),
  ];

  static const List<Product> _products = [
    Product(
      id: 'p_marg',
      commerceId: 'c_pizza',
      name: 'Pizza Margarita',
      description: 'Salsa, mozzarella y albahaca.',
      price: 24.90,
    ),
    Product(
      id: 'p_pepp',
      commerceId: 'c_pizza',
      name: 'Pizza Pepperoni',
      description: 'Pepperoni, mozzarella y salsa.',
      price: 29.90,
    ),
    Product(
      id: 'p_cb',
      commerceId: 'c_burger',
      name: 'Classic Burger',
      description: 'Carne, queso, lechuga y tomate.',
      price: 18.50,
    ),
    Product(
      id: 'p_fries',
      commerceId: 'c_burger',
      name: 'Papas fritas',
      description: 'Porción mediana.',
      price: 7.90,
    ),
    Product(
      id: 'p_water',
      commerceId: 'c_market',
      name: 'Agua 600ml',
      description: 'Sin gas.',
      price: 2.50,
    ),
    Product(
      id: 'p_snack',
      commerceId: 'c_market',
      name: 'Snack',
      description: 'Pack individual.',
      price: 3.80,
    ),
    Product(
      id: 's_pizza_class',
      commerceId: 'c_pizza',
      name: 'Clase de Pizza',
      description: 'Sesión práctica de 60 minutos.',
      price: 45.00,
      type: CatalogItemType.service,
      serviceMode: ServiceMode.both,
      serviceDurationMinutes: 60,
      serviceRequiresAppointment: true,
    ),
    Product(
      id: 's_burger_combo',
      commerceId: 'c_burger',
      name: 'Catering Burger Box',
      description: 'Servicio para eventos pequeños.',
      price: 120.00,
      type: CatalogItemType.service,
      serviceMode: ServiceMode.delivery,
      serviceDurationMinutes: 120,
      serviceRequiresAppointment: true,
    ),
    Product(
      id: 's_market_restock',
      commerceId: 'c_market',
      name: 'Reposición exprés',
      description: 'Reposición personalizada en 2 horas.',
      price: 35.00,
      type: CatalogItemType.service,
      serviceMode: ServiceMode.local,
      serviceDurationMinutes: 30,
      serviceRequiresAppointment: false,
    ),
  ];

  @override
  Future<List<Commerce>> listCommerces() async {
    await Future<void>.delayed(artificialDelay);
    return _commerces;
  }

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    await Future<void>.delayed(artificialDelay);
    return _products
        .where((item) => item.commerceId == commerceId && item.type.isProduct)
        .toList();
  }

  @override
  Future<List<Product>> listServices({required String commerceId}) async {
    await Future<void>.delayed(artificialDelay);
    return _products
        .where((item) => item.commerceId == commerceId && item.type.isService)
        .toList();
  }

  @override
  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  }) async {
    await Future<void>.delayed(artificialDelay);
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
