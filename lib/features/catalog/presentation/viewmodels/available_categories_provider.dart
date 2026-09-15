import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/commerce.dart';
import 'catalog_viewmodel.dart';

final availableCategoriesProvider =
    Provider<AsyncValue<List<CommerceCategory>>>((ref) {
      return ref
          .watch(catalogViewModelProvider)
          .whenData(deriveAvailableCategories);
    });

List<CommerceCategory> deriveAvailableCategories(Iterable<Commerce> commerces) {
  final seen = <String>{};
  final available = <CommerceCategory>[];

  for (final commerce in commerces) {
    for (final category in commerce.categoryMetadata) {
      final readableName = category.name.trim();
      if (readableName.isEmpty) continue;

      final identity = commerceCategoryIdentity(category);
      if (!seen.add(identity)) continue;

      available.add(
        CommerceCategory(
          name: readableName,
          id: _trimToNull(category.id),
          code: _trimToNull(category.code),
          slug: _trimToNull(category.slug),
        ),
      );
    }
  }

  return List<CommerceCategory>.unmodifiable(available);
}

String commerceCategoryIdentity(CommerceCategory category) {
  final id = _trimToNull(category.id);
  if (id != null) return 'id:${id.toLowerCase()}';

  final code = _trimToNull(category.code);
  if (code != null) return 'code:${code.toLowerCase()}';

  final slug = _trimToNull(category.slug);
  if (slug != null) return 'slug:${slug.toLowerCase()}';

  return 'name:${category.name.trim().toLowerCase()}';
}

String? _trimToNull(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
