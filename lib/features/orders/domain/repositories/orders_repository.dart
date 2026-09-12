import '../entities/delivery_location.dart';
import '../entities/courier_location.dart';
import '../entities/custom_delivery_request.dart';
import '../entities/order_item_input.dart';
import '../entities/order_detail.dart';
import '../entities/order_fulfillment_type.dart';
import '../entities/operational_message.dart';
import '../entities/order_summary.dart';

abstract class OrdersRepository {
  Future<OrderCreationResult> createOrder({
    required String merchantId,
    required OrderFulfillmentType fulfillmentType,
    required String currency,
    required List<OrderItemInput> items,
    String? address,
    DeliveryLocation? deliveryLocation,
    String? notes,
  });

  Future<OrderCreationResult> createCustomOrder({
    required CustomDeliveryRequest request,
    String currency = 'PYG',
    String? notes,
  });

  Future<OrderCreationResult> addItemsToOrder({
    required String orderId,
    required int expectedVersion,
    required List<OrderItemInput> items,
  });

  Future<List<OrderSummary>> listOrders({int limit = 20});

  Future<OrderDetail> getOrderDetail({required String orderId});

  Future<OperationalMessagePage> listOperationalMessages({
    required String orderId,
    int limit = 20,
    String? cursor,
  });

  Future<OperationalMessage> sendOperationalMessage({
    required String orderId,
    required OperationalMessageType type,
    String? text,
  });

  Future<CourierLocation?> getCourierLocation({required String orderId});
}

class OrderCreationResult {
  const OrderCreationResult({
    this.orderId,
    this.status,
    this.version,
    this.estimatedDeliveryCost,
    this.estimatedDeliveryAt,
    this.totalAmount,
    this.priceStatus,
  });

  final String? orderId;
  final String? status;
  final int? version;
  final double? estimatedDeliveryCost;
  final DateTime? estimatedDeliveryAt;
  final double? totalAmount;
  final String? priceStatus;
}

class OrderCreationException implements Exception {
  const OrderCreationException(
    this.message, {
    this.failure = OrderCreationFailure.unknown,
    this.unavailableProductIds = const <String>[],
  });

  final String message;
  final OrderCreationFailure failure;
  final List<String> unavailableProductIds;
}

enum OrderCreationFailure { unknown, unavailableProducts }

class OrderHistoryException implements Exception {
  const OrderHistoryException(this.message);

  final String message;
}

class CourierLocationException implements Exception {
  const CourierLocationException(this.message);

  final String message;
}

enum OperationalMessageFailure {
  validation,
  unauthorized,
  forbidden,
  notFound,
  orderStateConflict,
  rateLimited,
  network,
  server,
  unknown,
}

class OperationalMessageException implements Exception {
  const OperationalMessageException(
    this.message, {
    this.failure = OperationalMessageFailure.unknown,
    this.statusCode,
    this.code,
  });

  final String message;
  final OperationalMessageFailure failure;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}
