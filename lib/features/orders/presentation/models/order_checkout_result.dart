import '../../domain/entities/order_amounts.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/repositories/orders_repository.dart';

class OrderCheckoutResult {
  const OrderCheckoutResult({required this.creationResult, this.confirmation});

  final OrderCreationResult creationResult;
  final OrderConfirmationData? confirmation;
}

class OrderConfirmationData {
  const OrderConfirmationData({
    required this.orderId,
    required this.status,
    required this.items,
    required this.totalAmount,
    required this.currency,
    required this.fulfillmentType,
    required this.merchantName,
    this.address,
    this.notes,
    this.estimatedDeliveryAt,
    this.estimatedDeliveryMinutes,
    this.subtotal,
    this.deliveryFee,
    this.paymentMethod,
    this.cashAmount,
    this.changeDue,
    this.paymentStatus,
    this.contactPhone,
    this.addressReference,
    this.isServiceOrder = false,
  });

  /// Builds the same receipt model used by checkout from the final order
  /// snapshot. Keeping this conversion here lets the delivered confirmation
  /// show the actual items and totals returned by the orders API.
  factory OrderConfirmationData.fromOrderDetail(OrderDetail order) {
    final items = <OrderConfirmationItem>[
      for (final item in order.items)
        OrderConfirmationItem(
          name: item.productName,
          quantity: item.quantity,
          lineTotal: item.lineTotal ?? (item.unitPrice ?? 0) * item.quantity,
        ),
    ];
    if (items.isEmpty && order.customRequest != null) {
      items.add(
        OrderConfirmationItem(
          name: order.customRequest!.productDescription,
          quantity: 1,
          lineTotal: order.totalAmount ?? 0,
        ),
      );
    }

    final totalAmount =
        order.totalAmount ??
        items.fold<double>(0, (total, item) => total + item.lineTotal);
    return OrderConfirmationData(
      orderId: order.id,
      status: order.status,
      items: List<OrderConfirmationItem>.unmodifiable(items),
      totalAmount: totalAmount,
      currency: order.currency?.trim().isNotEmpty == true
          ? order.currency!.trim()
          : 'PYG',
      fulfillmentType: order.fulfillmentType,
      merchantName: order.merchantName?.trim().isNotEmpty == true
          ? order.merchantName!.trim()
          : 'Comercio',
      address: order.address,
      notes: order.notes,
      estimatedDeliveryAt: order.estimatedDeliveryAt,
      subtotal: order.subtotal,
      deliveryFee: order.deliveryFee,
      paymentMethod: order.paymentMethod,
      cashAmount: order.cashAmount,
      changeDue: order.changeDue,
      paymentStatus: order.paymentStatus,
      contactPhone: order.contactPhone,
      addressReference: order.addressReference,
      isServiceOrder: order.isServiceOrder,
    );
  }

  final String orderId;
  final String status;
  final List<OrderConfirmationItem> items;
  final double totalAmount;
  final String currency;
  final OrderFulfillmentType fulfillmentType;
  final String merchantName;
  final String? address;
  final String? notes;
  final DateTime? estimatedDeliveryAt;
  @Deprecated('Use estimatedDeliveryAt from the order API response.')
  final int? estimatedDeliveryMinutes;

  /// Amounts from the API; null when the response did not include them.
  final double? subtotal;
  final double? deliveryFee;
  final OrderPaymentMethod? paymentMethod;
  final double? cashAmount;
  final double? changeDue;
  final OrderPaymentStatus? paymentStatus;
  final String? contactPhone;
  final String? addressReference;

  /// Arranged by the merchant by phone; see [OrderDetail.isServiceOrder].
  final bool isServiceOrder;

  bool get isServiceAtCustomerAddress =>
      isServiceOrder && (address?.trim().isNotEmpty ?? false);
}

class OrderConfirmationItem {
  const OrderConfirmationItem({
    required this.name,
    required this.quantity,
    required this.lineTotal,
  });

  final String name;
  final int quantity;
  final double lineTotal;
}
