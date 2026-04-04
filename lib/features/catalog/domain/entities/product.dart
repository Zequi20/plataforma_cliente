import 'package:flutter/foundation.dart';

@immutable
class Product {
  const Product({
    required this.id,
    required this.commerceId,
    required this.name,
    required this.description,
    required this.price,
    this.imageUrl,
  });

  final String id;
  final String commerceId;
  final String name;
  final String description;
  final double price;
  final String? imageUrl;
}
