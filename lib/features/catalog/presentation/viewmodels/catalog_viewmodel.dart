import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/fake_catalog_repository.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/repositories/catalog_repository.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return const FakeCatalogRepository();
});

final catalogViewModelProvider =
    AsyncNotifierProvider<CatalogViewModel, List<Commerce>>(
  CatalogViewModel.new,
);

class CatalogViewModel extends AsyncNotifier<List<Commerce>> {
  @override
  Future<List<Commerce>> build() async {
    final repo = ref.read(catalogRepositoryProvider);
    return repo.listCommerces();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(catalogRepositoryProvider);
      return repo.listCommerces();
    });
  }
}
