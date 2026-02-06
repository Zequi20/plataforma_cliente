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
  ];

  @override
  Future<List<Commerce>> listCommerces() async {
    await Future<void>.delayed(artificialDelay);
    return _commerces;
  }

  @override
  Future<List<Product>> listProducts({required String commerceId}) async {
    await Future<void>.delayed(artificialDelay);
    return _products.where((p) => p.commerceId == commerceId).toList();
  }
}
