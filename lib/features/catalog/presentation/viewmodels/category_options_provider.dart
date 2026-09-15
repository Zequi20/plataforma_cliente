import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/category_option.dart';
import 'available_categories_provider.dart';

/// Visual category shortcuts for discovery surfaces.
///
/// The underlying [availableCategoriesProvider] is still derived exclusively
/// from loaded commerce metadata. Configured-only options are presentation
/// shortcuts and intentionally may lead to an empty result set.
final categoryOptionsProvider = Provider<AsyncValue<List<CategoryOption>>>((
  ref,
) {
  return ref
      .watch(availableCategoriesProvider)
      .whenData(enrichWithConfiguredCategoryOptions);
});
