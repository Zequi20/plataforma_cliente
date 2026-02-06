import '../entities/commerce.dart';
import '../entities/product.dart';

abstract class CatalogRepository {
  Future<List<Commerce>> listCommerces();

  Future<List<Product>> listProducts({required String commerceId});
}
