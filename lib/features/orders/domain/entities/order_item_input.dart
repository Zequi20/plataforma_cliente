import 'package:flutter/foundation.dart';

@immutable
class OrderItemInput {
  const OrderItemInput({required this.productId, required this.quantity});

  final String productId;
  final int quantity;
}
