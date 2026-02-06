import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/product.dart';
import 'catalog_viewmodel.dart';

final commerceProductsViewModelProvider = AsyncNotifierProvider.family<
    CommerceProductsViewModel,
    List<Product>,
    String>(
  CommerceProductsViewModel.new,
);

class CommerceProductsViewModel
    extends FamilyAsyncNotifier<List<Product>, String> {

  @override
  Future<List<Product>> build(String commerceId) async {
    final repo = ref.read(catalogRepositoryProvider);
    return repo.listProducts(commerceId: commerceId);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(catalogRepositoryProvider);
      return repo.listProducts(commerceId: arg);
    });
  }
}
