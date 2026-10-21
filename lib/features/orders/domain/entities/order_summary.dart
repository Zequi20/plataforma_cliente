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
    this.updatedAt,
    this.version,
    this.isCustom = false,
    this.productDescription,
    this.estimatedDeliveryCost,
    this.estimatedDeliveryAt,
    this.priceStatus,
    this.merchantId,
    this.hasServiceItems = false,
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
  final DateTime? updatedAt;
  final int? version;
  final bool isCustom;
  final String? productDescription;
  final double? estimatedDeliveryCost;
  final DateTime? estimatedDeliveryAt;
  final String? priceStatus;
  final String? merchantId;
  final bool hasServiceItems;

  bool get isServiceOrder =>
      isServiceOrderOf(fulfillmentType, hasServices: hasServiceItems);

  OrderSummary copyWith({
    String? status,
    DateTime? updatedAt,
    int? version,
    DateTime? estimatedDeliveryAt,
  }) {
    return OrderSummary(
      id: id,
      status: status ?? this.status,
      itemsCount: itemsCount,
      fulfillmentType: fulfillmentType,
      totalAmount: totalAmount,
      currency: currency,
      merchantName: merchantName,
      merchantImageUrl: merchantImageUrl,
      productImageUrls: productImageUrls,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      isCustom: isCustom,
      productDescription: productDescription,
      estimatedDeliveryCost: estimatedDeliveryCost,
      estimatedDeliveryAt: estimatedDeliveryAt ?? this.estimatedDeliveryAt,
      priceStatus: priceStatus,
      merchantId: merchantId,
      hasServiceItems: hasServiceItems,
    );
  }
}
