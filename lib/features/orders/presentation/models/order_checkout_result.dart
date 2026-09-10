import '../../domain/entities/order_fulfillment_type.dart';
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
  });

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
