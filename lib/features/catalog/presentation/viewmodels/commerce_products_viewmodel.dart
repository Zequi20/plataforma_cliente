import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';
import 'catalog_revision_provider.dart';
import 'catalog_viewmodel.dart';

final commerceProductsViewModelProvider =
    AsyncNotifierProvider.family<
      CommerceProductsViewModel,
      List<Product>,
      String
    >(CommerceProductsViewModel.new);

class CommerceProductsViewModel
    extends FamilyAsyncNotifier<List<Product>, String> {
  @override
  Future<List<Product>> build(String commerceId) async {
    ref.watch(catalogRevisionProvider);
    final repo = ref.read(catalogRepositoryProvider);
    return _loadCommerceCatalog(repo, commerceId: commerceId);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(catalogRepositoryProvider);
      return _loadCommerceCatalog(repo, commerceId: arg);
    });
  }

  Future<List<Product>> _loadCommerceCatalog(
    CatalogRepository repository, {
    required String commerceId,
  }) async {
    final responses = await Future.wait<List<Product>>([
      repository.listProducts(commerceId: commerceId),
      repository.listServices(commerceId: commerceId),
    ]);

    final mergedById = <String, Product>{
      for (final list in responses)
        for (final item in list) item.id: item,
    };

    return mergedById.values.toList(growable: false);
  }
}
