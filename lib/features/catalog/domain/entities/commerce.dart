import 'package:flutter/foundation.dart';

@immutable
class Commerce {
  const Commerce({
    required this.id,
    required this.name,
    required this.deliveryMinutes,
    required this.rating,
    this.category,
    this.categories = const <CommerceCategory>[],
    this.isOpen = true,
    this.imageUrl,
    this.description,
  });

  final String id;
  final String name;

  /// Legacy primary category kept for API and UI compatibility.
  final String? category;
  final List<CommerceCategory> categories;
  final int deliveryMinutes;
  final double rating;
  final bool isOpen;
  final String? imageUrl;
  final String? description;

  Iterable<CommerceCategory> get categoryMetadata sync* {
    if (categories.isNotEmpty) {
      yield* categories;
      return;
    }

    final legacyName = category?.trim() ?? '';
    if (legacyName.isNotEmpty) {
      yield CommerceCategory(name: legacyName);
    }
  }
}

@immutable
class CommerceCategory {
  const CommerceCategory({required this.name, this.id, this.code, this.slug});

  final String name;
  final String? id;
  final String? code;
  final String? slug;
}
