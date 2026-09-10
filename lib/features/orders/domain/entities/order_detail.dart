import 'package:flutter/foundation.dart';

import 'delivery_location.dart';
import 'custom_delivery_request.dart';
import 'order_fulfillment_type.dart';

@immutable
class OrderDetail {
  const OrderDetail({
    required this.id,
    required this.status,
    required this.items,
    this.version,
    this.fulfillmentType = OrderFulfillmentType.delivery,
    this.totalAmount,
    this.currency,
    this.merchantName,
    this.merchantId,
    this.address,
    this.deliveryLocation,
    this.notes,
    this.createdAt,
    this.updatedAt,
    this.isCustom = false,
    this.customRequest,
    this.estimatedDeliveryCost,
    this.estimatedDeliveryAt,
    this.priceStatus,
  });

  final String id;
  final String status;
  final List<OrderDetailItem> items;
  final int? version;
  final OrderFulfillmentType fulfillmentType;
  final double? totalAmount;
  final String? currency;
  final String? merchantName;
  final String? merchantId;
  final String? address;
  final DeliveryLocation? deliveryLocation;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final bool isCustom;
  final CustomDeliveryRequest? customRequest;
  final double? estimatedDeliveryCost;
  final DateTime? estimatedDeliveryAt;
  final String? priceStatus;

  bool get isPriceConfirmed => priceStatus?.toUpperCase() == 'CONFIRMED';

  OrderDetail copyWith({
    String? status,
    int? version,
    DateTime? updatedAt,
    DateTime? estimatedDeliveryAt,
  }) {
    return OrderDetail(
      id: id,
      status: status ?? this.status,
      items: items,
      version: version ?? this.version,
      fulfillmentType: fulfillmentType,
      totalAmount: totalAmount,
      currency: currency,
      merchantName: merchantName,
      merchantId: merchantId,
      address: address,
      deliveryLocation: deliveryLocation,
      notes: notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isCustom: isCustom,
      customRequest: customRequest,
      estimatedDeliveryCost: estimatedDeliveryCost,
      estimatedDeliveryAt: estimatedDeliveryAt ?? this.estimatedDeliveryAt,
      priceStatus: priceStatus,
    );
  }
}

@immutable
class OrderDetailItem {
  const OrderDetailItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    this.unitPrice,
    this.lineTotal,
  });

  final String productId;
  final String productName;
  final int quantity;
  final double? unitPrice;
  final double? lineTotal;
}
