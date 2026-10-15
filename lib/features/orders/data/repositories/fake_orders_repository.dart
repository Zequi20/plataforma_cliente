import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/courier_location.dart';
import '../../domain/entities/custom_delivery_request.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/operational_message.dart';
import '../../domain/entities/order_status_contract.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';

class FakeOrdersRepository implements OrdersRepository {
  FakeOrdersRepository({
    this.artificialDelay = const Duration(milliseconds: 250),
    List<OrderDetail>? seededOrders,
    Map<String, CourierLocation>? seededCourierLocations,
    Map<String, List<OperationalMessage>>? seededOperationalMessages,
  }) : _orders = List<OrderDetail>.from(seededOrders ?? _defaultOrders),
       _courierLocations = Map<String, CourierLocation>.from(
         seededCourierLocations ?? const <String, CourierLocation>{},
       ),
       _operationalMessages = <String, List<OperationalMessage>>{
         for (final entry
             in (seededOperationalMessages ??
                     const <String, List<OperationalMessage>>{})
                 .entries)
           entry.key: List<OperationalMessage>.from(entry.value),
       };

  final Duration artificialDelay;
  final List<OrderDetail> _orders;
  final Map<String, CourierLocation> _courierLocations;
  final Map<String, List<OperationalMessage>> _operationalMessages;
  int _sequence = 2000;
  int _messageSequence = 1;

  static const Duration defaultEstimatedDeliveryDuration = Duration(
    minutes: 30,
  );

  static final List<OrderDetail> _defaultOrders = <OrderDetail>[
    OrderDetail(
      id: 'o_1001',
      status: 'DELIVERED',
      version: 3,
      merchantName: 'La Pizzería',
      merchantId: 'c_pizza',
      address: 'Av. Mariscal Lopez 123',
      notes: 'Sin cebolla',
      createdAt: DateTime.utc(2026, 2, 10, 20, 30),
      estimatedDeliveryAt: DateTime.utc(2026, 2, 10, 21),
      totalAmount: 49.8,
      currency: 'PYG',
      items: <OrderDetailItem>[
        OrderDetailItem(
          productId: 'p_marg',
          productName: 'Pizza Margarita',
          quantity: 2,
          unitPrice: 24.9,
          lineTotal: 49.8,
        ),
      ],
    ),
  ];

  @override
  Future<OrderCreationResult> createOrder({
    required String merchantId,
    required OrderFulfillmentType fulfillmentType,
    required String currency,
    required List<OrderItemInput> items,
    String? address,
    DeliveryLocation? deliveryLocation,
    String? notes,
  }) async {
    await Future<void>.delayed(artificialDelay);
    if (items.isEmpty) {
      throw const OrderCreationException('Selecciona al menos un ítem.');
    }

    final normalizedCurrency = currency.trim().toUpperCase();
    if (normalizedCurrency.isEmpty) {
      throw const OrderCreationException(
        'No se pudo determinar la moneda del pedido.',
      );
    }

    String? normalizedAddress;
    DeliveryLocation? normalizedLocation;
    if (fulfillmentType.requiresAddress) {
      normalizedLocation = _normalizeDeliveryLocation(deliveryLocation);
      normalizedAddress = _resolveDeliveryAddress(
        address: address,
        deliveryLocation: normalizedLocation,
      );
    }

    final orderId = 'o_${_sequence++}';
    final orderItems = items
        .map(
          (item) => OrderDetailItem(
            productId: item.productId,
            productName: item.productId,
            quantity: item.quantity,
          ),
        )
        .toList(growable: false);
    final createdAt = DateTime.now().toUtc();
    _orders.insert(
      0,
      OrderDetail(
        id: orderId,
        status: 'CREATED',
        version: 0,
        merchantId: merchantId,
        fulfillmentType: fulfillmentType,
        address: normalizedAddress,
        deliveryLocation: normalizedLocation,
        notes: notes,
        currency: normalizedCurrency,
        createdAt: createdAt,
        estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
        items: orderItems,
      ),
    );
    return OrderCreationResult(
      orderId: orderId,
      status: 'CREATED',
      version: 0,
      estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
    );
  }

  @override
  Future<OrderCreationResult> createCustomOrder({
    required CustomDeliveryRequest request,
    String currency = 'PYG',
    String? notes,
  }) async {
    await Future<void>.delayed(artificialDelay);
    final orderId = 'o_${_sequence++}';
    const estimate = 12000.0;
    final createdAt = DateTime.now().toUtc();
    _orders.insert(
      0,
      OrderDetail(
        id: orderId,
        status: 'PLACED',
        version: 0,
        items: const <OrderDetailItem>[],
        currency: currency,
        address: request.destination.address,
        notes: notes,
        createdAt: createdAt,
        estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
        isCustom: true,
        customRequest: request,
        estimatedDeliveryCost: estimate,
        priceStatus: 'PENDING',
      ),
    );
    return OrderCreationResult(
      orderId: orderId,
      status: 'PLACED',
      version: 0,
      estimatedDeliveryCost: estimate,
      estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
      priceStatus: 'PENDING',
    );
  }

  @override
  Future<OrderCreationResult> addItemsToOrder({
    required String orderId,
    required int expectedVersion,
    required List<OrderItemInput> items,
  }) async {
    await Future<void>.delayed(artificialDelay);
    if (items.isEmpty) {
      throw const OrderCreationException('Selecciona al menos un ítem.');
    }

    final orderIndex = _orders.indexWhere((order) => order.id == orderId);
    if (orderIndex < 0) {
      throw const OrderCreationException(
        'No se encontró el pedido solicitado.',
      );
    }

    final existingOrder = _orders[orderIndex];
    if (!_canAddItemsToOrder(existingOrder.status)) {
      throw const OrderCreationException(
        'Este pedido ya no permite agregar ítems.',
      );
    }

    final currentVersion = existingOrder.version ?? 0;
    if (expectedVersion != currentVersion) {
      throw const OrderCreationException(
        'El pedido cambió mientras agregabas ítems. Intenta nuevamente.',
      );
    }

    final mergedItems = <String, OrderDetailItem>{
      for (final item in existingOrder.items) item.productId: item,
    };
    for (final item in items) {
      final existingItem = mergedItems[item.productId];
      if (existingItem == null) {
        mergedItems[item.productId] = OrderDetailItem(
          productId: item.productId,
          productName: item.productId,
          quantity: item.quantity,
        );
        continue;
      }
      mergedItems[item.productId] = OrderDetailItem(
        productId: existingItem.productId,
        productName: existingItem.productName,
        quantity: existingItem.quantity + item.quantity,
        unitPrice: existingItem.unitPrice,
        lineTotal: existingItem.unitPrice == null
            ? null
            : existingItem.unitPrice! * (existingItem.quantity + item.quantity),
      );
    }

    _orders[orderIndex] = OrderDetail(
      id: existingOrder.id,
      status: existingOrder.status,
      items: mergedItems.values.toList(growable: false),
      version: currentVersion + 1,
      fulfillmentType: existingOrder.fulfillmentType,
      totalAmount: existingOrder.totalAmount,
      currency: existingOrder.currency,
      merchantName: existingOrder.merchantName,
      merchantId: existingOrder.merchantId,
      address: existingOrder.address,
      deliveryLocation: existingOrder.deliveryLocation,
      notes: existingOrder.notes,
      createdAt: existingOrder.createdAt,
      updatedAt: DateTime.now().toUtc(),
      estimatedDeliveryAt: existingOrder.estimatedDeliveryAt,
    );

    return OrderCreationResult(
      orderId: existingOrder.id,
      status: 'UPDATED',
      version: currentVersion + 1,
    );
  }

  @override
  Future<List<OrderSummary>> listOrders({int limit = 20}) async {
    await Future<void>.delayed(artificialDelay);
    return _orders
        .take(limit)
        .map(
          (order) => OrderSummary(
            id: order.id,
            status: order.status,
            itemsCount: order.items.length,
            fulfillmentType: order.fulfillmentType,
            totalAmount: order.totalAmount,
            currency: order.currency,
            merchantName: order.merchantName,
            merchantImageUrl: null,
            productImageUrls: const <String>[],
            createdAt: order.createdAt,
            updatedAt: order.updatedAt,
            version: order.version,
            isCustom: order.isCustom,
            productDescription: order.customRequest?.productDescription,
            estimatedDeliveryCost: order.estimatedDeliveryCost,
            estimatedDeliveryAt: order.estimatedDeliveryAt,
            priceStatus: order.priceStatus,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<OrderDetail> getOrderDetail({required String orderId}) async {
    await Future<void>.delayed(artificialDelay);

    for (final order in _orders) {
      if (order.id == orderId) {
        return order;
      }
    }

    throw const OrderHistoryException('No se encontró el pedido solicitado.');
  }

  @override
  Future<OrderDetail> cancelOrder({
    required String orderId,
    required int expectedVersion,
  }) async {
    await Future<void>.delayed(artificialDelay);

    final index = _orders.indexWhere((order) => order.id == orderId);
    if (index < 0) {
      throw const OrderCancellationException(
        'No encontramos este pedido.',
        failure: OrderCancellationFailure.notFound,
      );
    }
    final order = _orders[index];
    final status = normalizeCanonicalOrderStatus(order.status);
    if (status == 'CANCELED') return order;
    if (status != 'PLACED') {
      throw const OrderCancellationException(
        OrderCancellationException.notCancelableMessage,
        failure: OrderCancellationFailure.notCancelable,
      );
    }
    if (order.version != expectedVersion) {
      throw const OrderCancellationException(
        OrderCancellationException.notCancelableMessage,
        failure: OrderCancellationFailure.versionConflict,
      );
    }

    final canceled = order.copyWith(
      status: 'CANCELED',
      version: (order.version ?? 0) + 1,
      updatedAt: DateTime.now().toUtc(),
    );
    _orders[index] = canceled;
    return canceled;
  }

  @override
  Future<OperationalMessagePage> listOperationalMessages({
    required String orderId,
    int limit = 20,
    String? cursor,
  }) async {
    await Future<void>.delayed(artificialDelay);
    if (limit < 1 || limit > 100) {
      throw const OperationalMessageException(
        'La cantidad solicitada no es válida.',
        failure: OperationalMessageFailure.validation,
      );
    }
    final normalizedOrderId = orderId.trim();
    if (!_orders.any((order) => order.id == normalizedOrderId)) {
      throw const OperationalMessageException(
        'No se encontró el pedido solicitado.',
        failure: OperationalMessageFailure.notFound,
      );
    }

    final messages =
        List<OperationalMessage>.from(
          _operationalMessages[normalizedOrderId] ??
              const <OperationalMessage>[],
        )..sort((a, b) {
          final byDate = a.createdAt.compareTo(b.createdAt);
          return byDate == 0 ? a.id.compareTo(b.id) : byDate;
        });
    var start = 0;
    final normalizedCursor = cursor?.trim();
    if (normalizedCursor != null && normalizedCursor.isNotEmpty) {
      final cursorIndex = messages.indexWhere(
        (message) => message.id == normalizedCursor,
      );
      if (cursorIndex < 0) {
        throw const OperationalMessageException(
          'La página solicitada no es válida.',
          failure: OperationalMessageFailure.validation,
        );
      }
      start = cursorIndex + 1;
    }

    final page = messages.skip(start).take(limit).toList(growable: false);
    final consumed = start + page.length;
    return OperationalMessagePage(
      messages: page,
      nextCursor: consumed < messages.length && page.isNotEmpty
          ? page.last.id
          : null,
    );
  }

  @override
  Future<OperationalMessage> sendOperationalMessage({
    required String orderId,
    required OperationalMessageType type,
    String? text,
  }) async {
    await Future<void>.delayed(artificialDelay);
    final normalizedOrderId = orderId.trim();
    final order = _orders
        .where((item) => item.id == normalizedOrderId)
        .firstOrNull;
    if (order == null) {
      throw const OperationalMessageException(
        'No se encontró el pedido solicitado.',
        failure: OperationalMessageFailure.notFound,
      );
    }
    final normalizedText = text?.trim();
    if (type.requiresText &&
        (normalizedText == null || normalizedText.isEmpty)) {
      throw const OperationalMessageException(
        'Escribe un mensaje antes de enviarlo.',
        failure: OperationalMessageFailure.validation,
      );
    }
    if (type.requiresText && normalizedText!.length > 300) {
      throw const OperationalMessageException(
        'El mensaje no puede superar los 300 caracteres.',
        failure: OperationalMessageFailure.validation,
      );
    }
    if (!type.requiresText &&
        normalizedText != null &&
        normalizedText.isNotEmpty) {
      throw const OperationalMessageException(
        'Los mensajes predefinidos no admiten texto adicional.',
        failure: OperationalMessageFailure.validation,
      );
    }

    final normalizedStatus = order.status.trim().toUpperCase();
    if (normalizedStatus != 'ASSIGNED' && normalizedStatus != 'PICKED_UP') {
      throw const OperationalMessageException(
        'El pedido ya no permite enviar mensajes.',
        failure: OperationalMessageFailure.orderStateConflict,
      );
    }

    final message = OperationalMessage(
      id: 'fake-message-${_messageSequence++}',
      orderId: normalizedOrderId,
      senderId: 'fake-courier',
      courierId: 'fake-courier',
      type: type,
      text: normalizedText ?? type.predefinedText!,
      createdAt: DateTime.now().toUtc(),
    );
    (_operationalMessages[normalizedOrderId] ??= <OperationalMessage>[]).add(
      message,
    );
    return message;
  }

  @override
  Future<CourierLocation?> getCourierLocation({required String orderId}) async {
    await Future<void>.delayed(artificialDelay);
    return _courierLocations[orderId];
  }

  bool _canAddItemsToOrder(String status) {
    final normalized = status.trim().toUpperCase().replaceAll('-', '_');
    return normalized == 'PENDING' ||
        normalized == 'CREATED' ||
        normalized == 'CONFIRMED';
  }

  String _resolveDeliveryAddress({
    required String? address,
    required DeliveryLocation? deliveryLocation,
  }) {
    final normalizedAddress = address?.trim() ?? '';
    if (normalizedAddress.isNotEmpty) {
      if (normalizedAddress.length < 6 && deliveryLocation == null) {
        throw const OrderCreationException('La dirección es demasiado corta.');
      }
      return normalizedAddress;
    }

    if (deliveryLocation == null) {
      throw const OrderCreationException(
        'Ingresa la dirección de entrega o usa tu ubicación actual.',
      );
    }
    return _gpsAddressFallback(deliveryLocation);
  }

  DeliveryLocation? _normalizeDeliveryLocation(DeliveryLocation? location) {
    if (location == null) return null;
    if (!_isValidCoordinate(location.latitude, min: -90, max: 90) ||
        !_isValidCoordinate(location.longitude, min: -180, max: 180)) {
      throw const OrderCreationException(
        'La ubicación seleccionada no es válida para el pedido.',
      );
    }

    final normalizedAddress = location.addressLabel?.trim();
    return location.copyWith(
      addressLabel: normalizedAddress == null || normalizedAddress.isEmpty
          ? null
          : normalizedAddress,
    );
  }

  String _gpsAddressFallback(DeliveryLocation location) {
    final normalizedAddress = location.addressLabel?.trim();
    if (normalizedAddress != null && normalizedAddress.isNotEmpty) {
      return normalizedAddress;
    }
    return 'GPS ${location.latitude.toStringAsFixed(6)}, '
        '${location.longitude.toStringAsFixed(6)}';
  }

  bool _isValidCoordinate(
    double coordinate, {
    required double min,
    required double max,
  }) {
    return coordinate.isFinite && coordinate >= min && coordinate <= max;
  }
}
