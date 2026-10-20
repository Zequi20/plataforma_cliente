import 'package:flutter/foundation.dart';

@immutable
class OrderItemInput {
  const OrderItemInput({
    required this.productId,
    required this.quantity,
    this.unitPrice,
  });

  final String productId;
  final int quantity;

  /// Unit price the customer accepted, taken from the API quote. The API
  /// compares it and never charges it; null when nothing was accepted yet.
  final num? unitPrice;
}
