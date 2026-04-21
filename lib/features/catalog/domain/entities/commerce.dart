import 'package:flutter/foundation.dart';

@immutable
class Commerce {
  const Commerce({
    required this.id,
    required this.name,
    required this.category,
    required this.deliveryMinutes,
    required this.rating,
    this.imageUrl,
    this.description,
  });

  final String id;
  final String name;
  final String category;
  final int deliveryMinutes;
  final double rating;
  final String? imageUrl;
  final String? description;
}
