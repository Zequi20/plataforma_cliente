import 'package:flutter/foundation.dart';

@immutable
class OrderSummary {
  const OrderSummary({
    required this.id,
    required this.status,
    required this.itemsCount,
    this.totalAmount,
    this.currency,
    this.merchantName,
    this.merchantImageUrl,
    this.productImageUrls = const <String>[],
    this.createdAt,
  });

  final String id;
  final String status;
  final int itemsCount;
  final double? totalAmount;
  final String? currency;
  final String? merchantName;
  final String? merchantImageUrl;
  final List<String> productImageUrls;
  final DateTime? createdAt;
}
