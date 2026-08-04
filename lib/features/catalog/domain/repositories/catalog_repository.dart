import '../entities/commerce.dart';
import '../entities/product.dart';

abstract class CatalogRepository {
  Future<List<Commerce>> listCommerces();

  Future<List<Product>> listProducts({required String commerceId});

  Future<List<Product>> listServices({required String commerceId});

  Future<List<ProductAvailabilityCheck>> checkProductAvailability({
    required String commerceId,
    required Iterable<String> productIds,
  });
}

class ProductAvailabilityCheck {
  const ProductAvailabilityCheck({
    required this.productId,
    required this.currentProduct,
  });

  final String productId;
  final Product? currentProduct;

  bool isPurchasableFor(String commerceId) {
    final product = currentProduct;
    return product != null &&
        product.commerceId == commerceId &&
        product.isPurchasable;
  }
}

class CatalogException implements Exception {
  const CatalogException(this.message);

  final String message;
}
