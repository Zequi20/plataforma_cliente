import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/catalog/domain/entities/product.dart';

void main() {
  group('product availability states', () {
    test('defines the four customer-facing labels', () {
      expect(ProductAvailabilityStatus.available.label, 'Disponible');
      expect(
        ProductAvailabilityStatus.paused.label,
        'No disponible temporalmente',
      );
      expect(ProductAvailabilityStatus.outOfStock.label, 'Sin stock');
      expect(ProductAvailabilityStatus.inactive.label, 'No disponible');
    });

    test('only active products are purchasable', () {
      for (final status in ProductAvailabilityStatus.values) {
        final product = Product(
          id: status.name,
          commerceId: 'commerce',
          name: status.label,
          description: '',
          price: 1000,
          available: status == ProductAvailabilityStatus.available,
          availabilityStatus: status,
        );

        expect(
          product.isPurchasable,
          status == ProductAvailabilityStatus.available,
        );
      }
    });

    test('inactive products stay out of the customer catalog', () {
      expect(
        ProductAvailabilityStatus.available.isVisibleInCustomerCatalog,
        isTrue,
      );
      expect(
        ProductAvailabilityStatus.paused.isVisibleInCustomerCatalog,
        isTrue,
      );
      expect(
        ProductAvailabilityStatus.outOfStock.isVisibleInCustomerCatalog,
        isTrue,
      );
      expect(
        ProductAvailabilityStatus.inactive.isVisibleInCustomerCatalog,
        isFalse,
      );
    });
  });
}
