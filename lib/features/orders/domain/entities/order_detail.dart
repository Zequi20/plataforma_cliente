import 'package:flutter/foundation.dart';

import 'delivery_location.dart';
import 'custom_delivery_request.dart';
import 'order_amounts.dart';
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
    this.subtotal,
    this.deliveryFee,
    this.paymentMethod,
    this.cashAmount,
    this.changeDue,
    this.paymentStatus,
    this.contactPhone,
    this.addressReference,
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

  /// Catalog orders only; null for custom orders, never computed locally.
  final double? subtotal;
  final double? deliveryFee;
  final OrderPaymentMethod? paymentMethod;
  final double? cashAmount;

  /// Known only when the total is final and covered by the declared cash.
  final double? changeDue;

  /// Null for responses that predate the payment contract.
  final OrderPaymentStatus? paymentStatus;

  /// Contact chosen for this order (catalog) or the custom request phone.
  final String? contactPhone;
  final String? addressReference;

  bool get isPriceConfirmed => priceStatus?.toUpperCase() == 'CONFIRMED';

  bool get isServiceOrder => isServiceOrderOf(
    fulfillmentType,
    hasServices: items.any((item) => item.isService),
  );

  /// The professional goes to [address]; otherwise the customer attends.
  bool get isServiceAtCustomerAddress =>
      isServiceOrder && (address?.trim().isNotEmpty ?? false);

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
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      paymentMethod: paymentMethod,
      cashAmount: cashAmount,
      changeDue: changeDue,
      paymentStatus: paymentStatus,
      contactPhone: contactPhone,
      addressReference: addressReference,
    );
  }
}

/// One stored order line. Two lines may share a product at different
/// historical prices (H07); they are never merged in the app.
@immutable
class OrderDetailItem {
  const OrderDetailItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    this.unitPrice,
    this.lineTotal,
    this.lineId,
    this.itemType,
  });

  final String productId;
  final String productName;
  final int quantity;
  final double? unitPrice;
  final double? lineTotal;

  /// Server line identity (position for orders created before it existed).
  final String? lineId;

  /// `PRODUCT` or `SERVICE` when the line snapshot has it.
  final String? itemType;

  bool get isService => itemType == 'SERVICE';
}
