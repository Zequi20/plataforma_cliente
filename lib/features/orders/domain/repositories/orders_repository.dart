import '../entities/courier_location.dart';
import '../entities/custom_delivery_request.dart';
import '../entities/order_amounts.dart';
import '../entities/order_creation_attempt.dart';
import '../entities/order_item_input.dart';
import '../entities/order_detail.dart';
import '../entities/order_fulfillment_type.dart';
import '../entities/operational_message.dart';
import '../entities/order_list_page.dart';

abstract class OrdersRepository {
  /// Authoritative amounts for a catalog cart (`POST /orders/quote`). It also
  /// rejects a closed merchant, unavailable items, an incompatible fulfillment
  /// and a currency other than PYG, before the customer confirms.
  Future<CatalogQuote> quoteCatalogOrder({
    required String merchantId,
    required OrderFulfillmentType fulfillmentType,
    required List<OrderItemInput> items,
  });

  /// Delivery estimate for a custom order, shown before it is created.
  Future<CustomDeliveryQuote> quoteCustomOrder({
    required CustomDeliveryLocation origin,
    required CustomDeliveryLocation destination,
  });

  /// Sends [attempt] exactly as stored: same `Idempotency-Key`, same body.
  /// Callers go through `OrderSubmissionService`, which keeps the attempt
  /// until the outcome is known.
  Future<OrderCreationResult> submitOrderCreation(OrderCreationAttempt attempt);

  /// Adds catalog items at their current price; earlier lines keep theirs.
  /// [acceptedTotal] is the resulting total the customer accepted.
  Future<OrderCreationResult> addItemsToOrder({
    required String orderId,
    required int expectedVersion,
    required List<OrderItemInput> items,
    num? acceptedTotal,
    String? acceptedCurrency,
    OrderPaymentSelection? payment,
  });

  /// Customer updates the payment before handover, e.g. to settle
  /// [OrderPaymentStatus.cashAmountPending].
  Future<OrderDetail> updateOrderPayment({
    required String orderId,
    required int expectedVersion,
    required OrderPaymentSelection payment,
  });

  /// One keyset page of the customer's orders.
  Future<OrderListPage> listOrdersPage({
    required OrderListScope scope,
    String? cursor,
    int limit = 20,
  });

  Future<OrderDetail> getOrderDetail({required String orderId});

  /// Customer cancellation, allowed only while the order is `PLACED`.
  /// Canceling an already canceled order succeeds without changes.
  Future<OrderDetail> cancelOrder({
    required String orderId,
    required int expectedVersion,
  });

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
    this.currency,
    this.isReplay = false,
    this.order,
  });

  final String? orderId;
  final String? status;
  final int? version;
  final double? estimatedDeliveryCost;
  final DateTime? estimatedDeliveryAt;
  final double? totalAmount;
  final String? priceStatus;
  final String? currency;

  /// True when the API answered with the stored response of an earlier send
  /// of the same attempt (`x-idempotent-replay: true`).
  final bool isReplay;

  /// Full order from the response, when it could be read.
  final OrderDetail? order;
}

/// Why a creation or update request failed, as far as the app can tell.
enum OrderCreationFailure {
  unknown,
  validation,
  unavailableProducts,

  /// 409 ORDER_AMOUNTS_CHANGED: nothing was created; [OrderCreationException]
  /// carries the current quote or preview to accept again.
  amountsChanged,

  /// 428 ACCEPTED_AMOUNTS_REQUIRED.
  acceptedAmountsRequired,
  merchantClosed,
  merchantUnavailable,
  fulfillmentNotAllowed,
  invalidFulfillmentMode,
  currencyNotSupported,
  cashAmountTooLow,
  versionConflict,
  notUpdatable,

  /// 409 "Duplicate idempotency key": the same attempt is still running.
  inProgress,

  /// 409 "Idempotency conflict": the key was used with another body.
  idempotencyConflict,
  unauthorized,
  forbidden,
  rateLimited,
  network,
  server,
}

class OrderCreationException implements Exception {
  const OrderCreationException(
    this.message, {
    this.failure = OrderCreationFailure.unknown,
    this.unavailableProductIds = const <String>[],
    this.statusCode,
    this.code,
    this.quote,
    this.preview,
    this.allowedFulfillmentTypes = const <OrderFulfillmentType>[],
    this.requiredTotal,
  });

  final String message;
  final OrderCreationFailure failure;
  final List<String> unavailableProductIds;
  final int? statusCode;
  final String? code;

  /// Current quote returned with [OrderCreationFailure.amountsChanged].
  final CatalogQuote? quote;

  /// Current addition preview returned with an items conflict.
  final ItemsAdditionPreview? preview;
  final List<OrderFulfillmentType> allowedFulfillmentTypes;

  /// Total the declared cash must cover ([OrderCreationFailure.cashAmountTooLow]).
  final num? requiredTotal;

  /// The request may have created the order: keep the attempt and reconcile
  /// with the same key and body. Definitive answers (validation and business
  /// conflicts from the handler) mean nothing was created.
  bool get isOutcomeUncertain => switch (failure) {
    OrderCreationFailure.network ||
    OrderCreationFailure.server ||
    OrderCreationFailure.inProgress ||
    OrderCreationFailure.idempotencyConflict ||
    OrderCreationFailure.unauthorized ||
    OrderCreationFailure.forbidden ||
    OrderCreationFailure.rateLimited => true,
    _ => false,
  };

  @override
  String toString() => message;
}

class OrderHistoryException implements Exception {
  const OrderHistoryException(this.message);

  final String message;
}

enum OrderCancellationFailure {
  /// The merchant already confirmed it, or it is on its way or delivered.
  notCancelable,

  /// The order changed since the version the app sent.
  versionConflict,
  notFound,
  forbidden,
  rateLimited,
  network,
  unknown,
}

class OrderCancellationException implements Exception {
  const OrderCancellationException(
    this.message, {
    this.failure = OrderCancellationFailure.unknown,
  });

  static const String notCancelableMessage =
      'El comercio ya aceptó tu pedido, ya no se puede cancelar.';

  final String message;
  final OrderCancellationFailure failure;

  @override
  String toString() => message;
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
