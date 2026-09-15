import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/catalog/domain/entities/commerce.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/available_categories_provider.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';

class _MutableCatalogViewModel extends CatalogViewModel {
  _MutableCatalogViewModel(this.initialCommerces);

  final List<Commerce> initialCommerces;

  @override
  Future<List<Commerce>> build() async => initialCommerces;

  void replaceCommerces(List<Commerce> commerces) {
    state = AsyncData(commerces);
  }
}

void main() {
  Commerce commerce(
    String id, {
    String? category,
    List<CommerceCategory> categories = const [],
  }) {
    return Commerce(
      id: id,
      name: 'Local $id',
      category: category,
      categories: categories,
      deliveryMinutes: 20,
      rating: 4,
    );
  }

  test('derives unique available categories from commerce metadata', () {
    final categories = deriveAvailableCategories([
      commerce('a', category: 'Comida'),
      commerce('b', category: ' comida '),
      commerce(
        'c',
        categories: const [
          CommerceCategory(id: 'pharmacy', name: 'Farmacia'),
          CommerceCategory(id: 'pharmacy', name: 'Farmacia duplicada'),
        ],
      ),
      commerce('d', category: ''),
      commerce('e', category: null),
    ]);

    expect(categories.map((category) => category.name), ['Comida', 'Farmacia']);
  });

  test('supports multiple categories and stable functional identities', () {
    final categories = deriveAvailableCategories([
      commerce(
        'a',
        categories: const [
          CommerceCategory(code: 'FOOD', name: 'Comida'),
          CommerceCategory(slug: 'pharmacy', name: 'Farmacia'),
        ],
      ),
      commerce(
        'b',
        categories: const [
          CommerceCategory(code: 'food', name: 'Alimentos'),
          CommerceCategory(id: 'food', name: 'Categoría con otro id'),
          CommerceCategory(name: '  '),
        ],
      ),
    ]);

    expect(categories.map((category) => category.name), [
      'Comida',
      'Farmacia',
      'Categoría con otro id',
    ]);
  });

  test('does not add categories from frontend presentation config', () {
    final categories = deriveAvailableCategories([
      commerce('a', category: 'Farmacia'),
    ]);

    expect(categories.map((category) => category.name), ['Farmacia']);
    expect(categories.any((category) => category.name == 'Helados'), isFalse);
  });

  test('recalculates when the base commerce list changes', () async {
    final container = ProviderContainer(
      overrides: [
        catalogViewModelProvider.overrideWith(
          () => _MutableCatalogViewModel([commerce('a', category: 'Comida')]),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(catalogViewModelProvider.future);
    expect(
      container
          .read(availableCategoriesProvider)
          .requireValue
          .map((category) => category.name),
      ['Comida'],
    );

    final catalogViewModel =
        container.read(catalogViewModelProvider.notifier)
            as _MutableCatalogViewModel;
    catalogViewModel.replaceCommerces([commerce('b', category: 'Farmacia')]);

    expect(
      container
          .read(availableCategoriesProvider)
          .requireValue
          .map((category) => category.name),
      ['Farmacia'],
    );
  });
}
