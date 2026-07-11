import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_provider.dart';
import '../../data/repositories/api_catalog_repository.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/repositories/catalog_repository.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return ApiCatalogRepository(dio: ref.read(dioProvider));
});

final catalogViewModelProvider =
    AsyncNotifierProvider<CatalogViewModel, List<Commerce>>(
      CatalogViewModel.new,
    );

class CatalogViewModel extends AsyncNotifier<List<Commerce>> {
  @override
  Future<List<Commerce>> build() async {
    final repo = ref.read(catalogRepositoryProvider);
    final commerces = await repo.listCommerces();
    return _openCommerces(commerces);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(catalogRepositoryProvider);
      final commerces = await repo.listCommerces();
      return _openCommerces(commerces);
    });
  }

  List<Commerce> _openCommerces(List<Commerce> commerces) {
    return commerces
        .where((commerce) => commerce.isOpen)
        .toList(growable: false);
  }
}
