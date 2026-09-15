import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';
import 'catalog_revision_provider.dart';
import 'catalog_viewmodel.dart';

@immutable
class HomeProductSearchResult {
  const HomeProductSearchResult({
    required this.product,
    required this.commerce,
  });

  final Product product;
  final Commerce commerce;
}

final homeProductSearchIndexProvider =
    FutureProvider<List<HomeProductSearchResult>>((ref) async {
      ref.watch(catalogRevisionProvider);
      final commerces = await ref.watch(catalogViewModelProvider.future);
      if (commerces.isEmpty) return const <HomeProductSearchResult>[];

      final repository = ref.read(catalogRepositoryProvider);
      final productsByCommerce = await Future.wait(
        commerces.map(
          (commerce) => _loadCommerceProducts(repository, commerce: commerce),
        ),
      );

      return productsByCommerce
          .expand((entries) => entries)
          .toList(growable: false);
    });

final homeProductSearchProvider =
    Provider.family<AsyncValue<List<HomeProductSearchResult>>, String>((
      ref,
      query,
    ) {
      final normalizedQuery = _normalizeSearchText(query);
      if (normalizedQuery.isEmpty) {
        return const AsyncValue.data(<HomeProductSearchResult>[]);
      }

      final tokens = normalizedQuery
          .split(RegExp(r'\s+'))
          .where((token) => token.isNotEmpty)
          .toList(growable: false);
      final indexState = ref.watch(homeProductSearchIndexProvider);

      return indexState.whenData((entries) {
        final filtered = <HomeProductSearchResult>[
          for (final entry in entries)
            if (_matchesQuery(
              entry,
              normalizedQuery: normalizedQuery,
              tokens: tokens,
            ))
              entry,
        ];

        filtered.sort((a, b) {
          final scoreA = _searchScore(
            a,
            normalizedQuery: normalizedQuery,
            tokens: tokens,
          );
          final scoreB = _searchScore(
            b,
            normalizedQuery: normalizedQuery,
            tokens: tokens,
          );
          if (scoreA != scoreB) return scoreB.compareTo(scoreA);

          final nameComparison = a.product.name.toLowerCase().compareTo(
            b.product.name.toLowerCase(),
          );
          if (nameComparison != 0) return nameComparison;

          return a.commerce.name.toLowerCase().compareTo(
            b.commerce.name.toLowerCase(),
          );
        });

        return filtered;
      });
    });

Future<List<HomeProductSearchResult>> _loadCommerceProducts(
  CatalogRepository repository, {
  required Commerce commerce,
}) async {
  try {
    final responses = await Future.wait<List<Product>>([
      repository.listProducts(commerceId: commerce.id),
      repository.listServices(commerceId: commerce.id),
    ]);

    final mergedById = <String, Product>{
      for (final list in responses)
        for (final item in list) item.id: item,
    };

    return mergedById.values
        .where((product) => product.isVisibleInCustomerCatalog)
        .map(
          (product) =>
              HomeProductSearchResult(product: product, commerce: commerce),
        )
        .toList(growable: false);
  } on CatalogException catch (error) {
    _debugLog('search index skipped commerce ${commerce.id}: ${error.message}');
    return const <HomeProductSearchResult>[];
  }
}

bool _matchesQuery(
  HomeProductSearchResult result, {
  required String normalizedQuery,
  required List<String> tokens,
}) {
  final haystack = _searchHaystack(result);
  if (haystack.contains(normalizedQuery)) return true;
  if (tokens.isEmpty) return false;

  for (final token in tokens) {
    if (!haystack.contains(token)) return false;
  }
  return true;
}

int _searchScore(
  HomeProductSearchResult result, {
  required String normalizedQuery,
  required List<String> tokens,
}) {
  final productName = _normalizeSearchText(result.product.name);
  final commerceName = _normalizeSearchText(result.commerce.name);
  final description = _normalizeSearchText(result.product.description);
  final itemType = _normalizeSearchText(
    '${result.product.type.label} ${result.product.type.apiValue}',
  );
  final category = _normalizeSearchText(
    result.commerce.categoryMetadata.map((item) => item.name).join(' '),
  );

  var score = 0;
  if (productName.startsWith(normalizedQuery)) score += 100;
  if (productName.contains(normalizedQuery)) score += 60;
  if (commerceName.contains(normalizedQuery)) score += 25;
  if (description.contains(normalizedQuery)) score += 20;
  if (itemType.contains(normalizedQuery)) score += 18;
  if (category.contains(normalizedQuery)) score += 15;

  for (final token in tokens) {
    if (productName.startsWith(token)) score += 16;
    if (productName.contains(token)) score += 10;
    if (commerceName.contains(token)) score += 6;
    if (description.contains(token)) score += 4;
    if (itemType.contains(token)) score += 4;
    if (category.contains(token)) score += 3;
  }

  return score;
}

String _searchHaystack(HomeProductSearchResult result) {
  final product = result.product;
  final commerce = result.commerce;
  return _normalizeSearchText(
    '${product.name} ${product.description} ${product.type.label} '
    '${product.type.apiValue} ${commerce.name} '
    '${commerce.categoryMetadata.map((item) => item.name).join(' ')}',
  );
}

String _normalizeSearchText(String value) {
  var normalized = value.toLowerCase().trim();
  const replacements = <String, String>{
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
  };

  replacements.forEach((from, to) {
    normalized = normalized.replaceAll(from, to);
  });
  return normalized.replaceAll(RegExp(r'\s+'), ' ');
}

void _debugLog(String message) {
  if (!kDebugMode) return;
  debugPrint('HomeProductSearch -> $message');
}
