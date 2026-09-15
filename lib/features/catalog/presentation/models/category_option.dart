import 'package:flutter/material.dart';

import '../../domain/entities/commerce.dart';
import '../config/category_presentation_config.dart';
import '../viewmodels/available_categories_provider.dart';

@immutable
class CategoryOption {
  const CategoryOption({
    required this.functionalId,
    required this.label,
    required this.icon,
    required this.order,
    required this.isKnown,
    this.presentationKey,
    this.iconAsset,
  });

  final String functionalId;
  final String label;
  final IconData icon;
  final String? iconAsset;
  final int order;
  final bool isKnown;
  final String? presentationKey;
}

class CategoryOptionIcon extends StatelessWidget {
  const CategoryOptionIcon(this.option, {super.key, this.size, this.color});

  final CategoryOption option;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final asset = option.iconAsset;
    if (asset != null && asset.isNotEmpty) {
      return Image.asset(
        asset,
        width: size,
        height: size,
        color: color,
        errorBuilder: (context, error, stackTrace) =>
            Icon(option.icon, size: size, color: color),
      );
    }
    return Icon(option.icon, size: size, color: color);
  }
}

List<CategoryOption> enrichWithPresentationConfig(
  Iterable<CommerceCategory> availableCategories,
) {
  final options = <CategoryOption>[
    for (final category in availableCategories) _categoryOptionFrom(category),
  ]..sort(_compareCategoryOptions);

  return List<CategoryOption>.unmodifiable(options);
}

/// Builds the category shortcuts shown by discovery surfaces.
///
/// Available commerce metadata remains the source of functional categories.
/// The presentation registry only contributes visual shortcuts for known
/// categories that are not currently represented by a commerce. Those
/// shortcuts intentionally keep a presentation-only identity, so selecting
/// one produces an empty result instead of inventing a commerce match.
List<CategoryOption> enrichWithConfiguredCategoryOptions(
  Iterable<CommerceCategory> availableCategories,
) {
  final options = <CategoryOption>[
    ...enrichWithPresentationConfig(availableCategories),
  ];
  final availablePresentationKeys = <String>{
    for (final option in options)
      if (option.presentationKey != null) option.presentationKey!,
  };

  for (final presentation in categoryPresentationConfig) {
    if (!availablePresentationKeys.add(presentation.key)) continue;
    options.add(
      CategoryOption(
        functionalId:
            'presentation:${normalizeCategoryPresentationKey(presentation.key)}',
        label: presentation.label ?? presentation.key,
        icon: presentation.icon,
        iconAsset: presentation.iconAsset,
        order: presentation.order,
        isKnown: true,
        presentationKey: presentation.key,
      ),
    );
  }

  options.sort(_compareCategoryOptions);
  return List<CategoryOption>.unmodifiable(options);
}

bool categoryMatchesFunctionalId(
  String functionalId,
  CommerceCategory category,
) {
  return functionalId == commerceCategoryIdentity(category);
}

CategoryOption _categoryOptionFrom(CommerceCategory category) {
  final presentation = _presentationForCategory(category);
  final fallbackLabel = category.name.trim();
  final visual = presentation ?? unknownCategoryPresentation;

  return CategoryOption(
    functionalId: commerceCategoryIdentity(category),
    label: presentation?.label ?? fallbackLabel,
    icon: visual.icon,
    iconAsset: visual.iconAsset,
    order: visual.order,
    isKnown: presentation != null,
    presentationKey: presentation?.key,
  );
}

CategoryPresentation? _presentationForCategory(CommerceCategory category) {
  for (final candidate in <String?>[
    category.id,
    category.code,
    category.slug,
    category.name,
  ]) {
    final value = candidate?.trim();
    if (value == null || value.isEmpty) continue;
    final presentation = categoryPresentationFor(value);
    if (presentation != null) return presentation;
  }
  return null;
}

int _compareCategoryOptions(CategoryOption a, CategoryOption b) {
  if (a.isKnown != b.isKnown) return a.isKnown ? -1 : 1;
  if (!a.isKnown && !b.isKnown) {
    final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    if (byLabel != 0) return byLabel;
  }
  final byOrder = a.order.compareTo(b.order);
  if (byOrder != 0) return byOrder;
  final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
  if (byLabel != 0) return byLabel;
  return a.functionalId.compareTo(b.functionalId);
}
