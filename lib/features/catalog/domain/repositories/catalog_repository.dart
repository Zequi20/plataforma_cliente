import '../entities/commerce.dart';
import '../entities/product.dart';

abstract class CatalogRepository {
  Future<List<Commerce>> listCommerces();

  Future<List<Product>> listProducts({required String commerceId});

  Future<List<Product>> listServices({required String commerceId});
}

class CatalogException implements Exception {
  const CatalogException(this.message);

  final String message;
}
