import '../entities/order_item_input.dart';
import '../entities/order_detail.dart';
import '../entities/order_summary.dart';

abstract class OrdersRepository {
  Future<OrderCreationResult> createOrder({
    required String merchantId,
    required List<OrderItemInput> items,
    String? address,
    String? notes,
  });

  Future<List<OrderSummary>> listOrders({int limit = 20});

  Future<OrderDetail> getOrderDetail({required String orderId});
}

class OrderCreationResult {
  const OrderCreationResult({this.orderId, this.status});

  final String? orderId;
  final String? status;
}

class OrderCreationException implements Exception {
  const OrderCreationException(this.message);

  final String message;
}

class OrderHistoryException implements Exception {
  const OrderHistoryException(this.message);

  final String message;
}
