import 'package:flutter/foundation.dart';

import 'order_fulfillment_type.dart';

@immutable
class OrderSummary {
  const OrderSummary({
    required this.id,
    required this.status,
    required this.itemsCount,
    this.fulfillmentType = OrderFulfillmentType.delivery,
    this.totalAmount,
    this.currency,
    this.merchantName,
    this.merchantImageUrl,
    this.productImageUrls = const <String>[],
    this.createdAt,
    this.isCustom = false,
    this.productDescription,
    this.estimatedDeliveryCost,
    this.priceStatus,
  });

  final String id;
  final String status;
  final int itemsCount;
  final OrderFulfillmentType fulfillmentType;
  final double? totalAmount;
  final String? currency;
  final String? merchantName;
  final String? merchantImageUrl;
  final List<String> productImageUrls;
  final DateTime? createdAt;
  final bool isCustom;
  final String? productDescription;
  final double? estimatedDeliveryCost;
  final String? priceStatus;
}
