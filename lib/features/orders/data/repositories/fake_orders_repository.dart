import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/courier_location.dart';
import '../../domain/entities/custom_delivery_request.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/operational_message.dart';
import '../../domain/entities/order_status_contract.dart';
import '../../domain/entities/order_amounts.dart';
import '../../domain/entities/order_creation_attempt.dart';
import '../../domain/entities/order_list_page.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';

class FakeOrdersRepository implements OrdersRepository {
  FakeOrdersRepository({
    this.artificialDelay = const Duration(milliseconds: 250),
    List<OrderDetail>? seededOrders,
    Map<String, CourierLocation>? seededCourierLocations,
    Map<String, List<OperationalMessage>>? seededOperationalMessages,
    this.productPrices = const <String, num>{},
    this.productNames = const <String, String>{},
    this.productTypes = const <String, String>{},
    this.merchantDeliveryFees = const <String, num>{},
    this.closedMerchantIds = const <String>{},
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

  /// Catalog prices used by the fake quote; items without one use the price
  /// sent by the client or 10.000.
  final Map<String, num> productPrices;
  final Map<String, String> productNames;

  /// `PRODUCT`/`SERVICE` snapshot of each line, like the API keeps it.
  final Map<String, String> productTypes;
  final Map<String, num> merchantDeliveryFees;
  final Set<String> closedMerchantIds;
  final List<OrderDetail> _orders;

  /// Replays the stored result for a repeated idempotency key, like the API.
  final Map<String, OrderCreationResult> _resultsByKey =
      <String, OrderCreationResult>{};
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
  Future<CatalogQuote> quoteCatalogOrder({
    required String merchantId,
    required OrderFulfillmentType fulfillmentType,
    required List<OrderItemInput> items,
  }) async {
    await Future<void>.delayed(artificialDelay);
    if (items.isEmpty) {
      throw const OrderCreationException(
        'Selecciona al menos un ítem.',
        failure: OrderCreationFailure.validation,
      );
    }
    if (closedMerchantIds.contains(merchantId)) {
      throw const OrderCreationException(
        'El comercio no está recibiendo pedidos en este momento. Tu carrito se conserva.',
        failure: OrderCreationFailure.merchantClosed,
        statusCode: 409,
        code: 'MERCHANT_CLOSED',
      );
    }
    final lines = <CatalogQuoteLine>[
      for (final item in items)
        CatalogQuoteLine(
          productId: item.productId,
          name: productNames[item.productId] ?? item.productId,
          quantity: item.quantity,
          unitPrice: productPrices[item.productId] ?? item.unitPrice ?? 10000,
          lineTotal:
              (productPrices[item.productId] ?? item.unitPrice ?? 10000) *
              item.quantity,
        ),
    ];
    final subtotal = lines.fold<num>(0, (sum, line) => sum + line.lineTotal);
    final fee = fulfillmentType.requiresAddress
        ? (merchantDeliveryFees[merchantId] ?? 0)
        : 0;
    return CatalogQuote(
      merchantId: merchantId,
      fulfillmentType: fulfillmentType,
      currency: 'PYG',
      lines: lines,
      subtotal: subtotal,
      deliveryFee: fee,
      total: subtotal + fee,
    );
  }

  @override
  Future<CustomDeliveryQuote> quoteCustomOrder({
    required CustomDeliveryLocation origin,
    required CustomDeliveryLocation destination,
  }) async {
    await Future<void>.delayed(artificialDelay);
    return const CustomDeliveryQuote(
      estimatedDeliveryCost: 12000,
      currency: 'PYG',
      distanceKm: 3.2,
    );
  }

  @override
  Future<OrderCreationResult> submitOrderCreation(
    OrderCreationAttempt attempt,
  ) async {
    await Future<void>.delayed(artificialDelay);
    final stored = _resultsByKey[attempt.idempotencyKey];
    if (stored != null) {
      return OrderCreationResult(
        orderId: stored.orderId,
        status: stored.status,
        version: stored.version,
        estimatedDeliveryCost: stored.estimatedDeliveryCost,
        estimatedDeliveryAt: stored.estimatedDeliveryAt,
        totalAmount: stored.totalAmount,
        priceStatus: stored.priceStatus,
        currency: stored.currency,
        isReplay: true,
      );
    }
    final result = switch (attempt.kind) {
      OrderCreationKind.catalog => _createCatalogOrder(attempt.payload),
      OrderCreationKind.custom => _createCustomOrder(attempt.payload),
    };
    _resultsByKey[attempt.idempotencyKey] = result;
    return result;
  }

  OrderCreationResult _createCatalogOrder(Map<String, Object?> payload) {
    final merchantId = payload['merchantId']?.toString() ?? '';
    if (closedMerchantIds.contains(merchantId)) {
      throw const OrderCreationException(
        'El comercio no está recibiendo pedidos en este momento. Tu carrito se conserva.',
        failure: OrderCreationFailure.merchantClosed,
        statusCode: 409,
        code: 'MERCHANT_CLOSED',
      );
    }
    final fulfillmentType = orderFulfillmentTypeFromRaw(
      payload['fulfillmentType']?.toString(),
    );
    final rawItems = payload['items'];
    final items = <OrderDetailItem>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final productId = raw['productId']?.toString() ?? '';
        final quantity = parseApiAmount(raw['quantity'])?.toInt() ?? 1;
        final unitPrice = parseApiAmount(raw['unitPrice'])?.toDouble();
        items.add(
          OrderDetailItem(
            productId: productId,
            productName: productNames[productId] ?? productId,
            quantity: quantity,
            unitPrice: unitPrice,
            lineTotal: unitPrice == null ? null : unitPrice * quantity,
            lineId: '${items.length + 1}',
            itemType: productTypes[productId],
          ),
        );
      }
    }
    if (items.isEmpty) {
      throw const OrderCreationException(
        'Selecciona al menos un ítem.',
        failure: OrderCreationFailure.validation,
      );
    }
    final accepted = payload['acceptedAmounts'];
    final total = accepted is Map
        ? parseApiAmount(accepted['total'])?.toDouble()
        : null;
    final fee = accepted is Map
        ? parseApiAmount(accepted['deliveryFee'])?.toDouble()
        : null;
    final location = payload['deliveryLocation'];
    final payment = orderPaymentMethodFromRaw(payload['paymentMethod']);
    final cashAmount = parseApiAmount(payload['cashAmount'])?.toDouble();
    final orderId = 'o_${_sequence++}';
    final createdAt = DateTime.now().toUtc();
    _orders.insert(
      0,
      OrderDetail(
        id: orderId,
        status: 'PLACED',
        version: 0,
        merchantId: merchantId,
        merchantName: payload['merchantName']?.toString(),
        fulfillmentType: fulfillmentType,
        address: payload['address']?.toString(),
        deliveryLocation: location is Map
            ? DeliveryLocation(
                latitude: (location['latitude'] as num).toDouble(),
                longitude: (location['longitude'] as num).toDouble(),
                addressLabel: payload['address']?.toString(),
              )
            : null,
        addressReference: payload['addressReference']?.toString(),
        contactPhone: payload['contactPhone']?.toString(),
        notes: payload['notes']?.toString(),
        currency: payload['currency']?.toString() ?? 'PYG',
        createdAt: createdAt,
        estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
        items: items,
        totalAmount: total,
        deliveryFee: fee,
        subtotal: total == null || fee == null ? null : total - fee,
        paymentMethod: payment,
        cashAmount: cashAmount,
        changeDue: cashAmount != null && total != null && cashAmount >= total
            ? cashAmount - total
            : null,
        paymentStatus: _paymentStatus(payment, cashAmount, total),
      ),
    );
    return OrderCreationResult(
      orderId: orderId,
      status: 'PLACED',
      version: 0,
      totalAmount: total,
      currency: payload['currency']?.toString() ?? 'PYG',
      estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
      order: _orders.first,
    );
  }

  OrderCreationResult _createCustomOrder(Map<String, Object?> payload) {
    final request = _customRequestFromPayload(payload);
    final orderId = 'o_${_sequence++}';
    const estimate = 12000.0;
    final createdAt = DateTime.now().toUtc();
    final payment = orderPaymentMethodFromRaw(payload['paymentMethod']);
    final cashAmount = parseApiAmount(payload['cashAmount'])?.toDouble();
    _orders.insert(
      0,
      OrderDetail(
        id: orderId,
        status: 'PLACED',
        version: 0,
        items: const <OrderDetailItem>[],
        currency: payload['currency']?.toString() ?? 'PYG',
        address: request?.destination.address,
        notes: payload['notes']?.toString(),
        createdAt: createdAt,
        estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
        isCustom: true,
        customRequest: request,
        contactPhone: request?.contactPhone,
        estimatedDeliveryCost: estimate,
        priceStatus: 'PENDING',
        paymentMethod: payment,
        cashAmount: cashAmount,
        paymentStatus: _paymentStatus(payment, cashAmount, null),
      ),
    );
    return OrderCreationResult(
      orderId: orderId,
      status: 'PLACED',
      version: 0,
      estimatedDeliveryCost: estimate,
      estimatedDeliveryAt: createdAt.add(defaultEstimatedDeliveryDuration),
      priceStatus: 'PENDING',
      currency: payload['currency']?.toString() ?? 'PYG',
      order: _orders.first,
    );
  }

  CustomDeliveryRequest? _customRequestFromPayload(
    Map<String, Object?> payload,
  ) {
    CustomDeliveryLocation? location(Object? raw) {
      if (raw is! Map) return null;
      return CustomDeliveryLocation(
        latitude: (raw['latitude'] as num).toDouble(),
        longitude: (raw['longitude'] as num).toDouble(),
        label: raw['label']?.toString(),
        address: raw['address']?.toString(),
      );
    }

    final origin = location(payload['origin']);
    final destination = location(payload['destination']);
    if (origin == null || destination == null) return null;
    return CustomDeliveryRequest(
      origin: origin,
      productDescription: payload['productDescription']?.toString() ?? '',
      destination: destination,
      contactPhone: payload['contactPhone']?.toString() ?? '',
    );
  }

  OrderPaymentStatus? _paymentStatus(
    OrderPaymentMethod? method,
    double? cashAmount,
    double? total,
  ) {
    if (method == null) return OrderPaymentStatus.notSpecified;
    if (method == OrderPaymentMethod.transfer) {
      return OrderPaymentStatus.transferSelected;
    }
    if (cashAmount == null) return OrderPaymentStatus.cashAmountNotDeclared;
    if (total == null) return OrderPaymentStatus.cashAwaitingTotal;
    return cashAmount >= total
        ? OrderPaymentStatus.cashCovered
        : OrderPaymentStatus.cashAmountPending;
  }

  @override
  Future<OrderCreationResult> addItemsToOrder({
    required String orderId,
    required int expectedVersion,
    required List<OrderItemInput> items,
    num? acceptedTotal,
    String? acceptedCurrency,
    OrderPaymentSelection? payment,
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
        failure: OrderCreationFailure.notUpdatable,
      );
    }

    final currentVersion = existingOrder.version ?? 0;
    if (expectedVersion != currentVersion) {
      throw const OrderCreationException(
        'El pedido cambió mientras agregabas ítems. Intenta nuevamente.',
        failure: OrderCreationFailure.versionConflict,
      );
    }

    // Earlier lines keep their price; new units are separate lines (H07).
    final lines = List<OrderDetailItem>.of(existingOrder.items);
    num added = 0;
    for (final item in items) {
      final price = productPrices[item.productId] ?? item.unitPrice ?? 10000;
      added += price * item.quantity;
      // Like the API, units join a line only at the identical price.
      final sameLine = lines.indexWhere(
        (line) =>
            line.productId == item.productId &&
            sameAmount(line.unitPrice, price),
      );
      if (sameLine >= 0) {
        final line = lines[sameLine];
        final quantity = line.quantity + item.quantity;
        lines[sameLine] = OrderDetailItem(
          productId: line.productId,
          productName: line.productName,
          quantity: quantity,
          unitPrice: line.unitPrice,
          lineTotal: (price * quantity).toDouble(),
          lineId: line.lineId,
          itemType: line.itemType,
        );
        continue;
      }
      lines.add(
        OrderDetailItem(
          productId: item.productId,
          productName: productNames[item.productId] ?? item.productId,
          quantity: item.quantity,
          unitPrice: price.toDouble(),
          lineTotal: (price * item.quantity).toDouble(),
          lineId: '${lines.length + 1}',
        ),
      );
    }
    final previousTotal = existingOrder.totalAmount ?? 0;
    final newTotal = previousTotal + added;
    if (acceptedTotal != null && !sameAmount(acceptedTotal, newTotal)) {
      throw OrderCreationException(
        'Los importes cambiaron. Revisa el nuevo total y confírmalo para continuar.',
        failure: OrderCreationFailure.amountsChanged,
        statusCode: 409,
        code: 'ORDER_AMOUNTS_CHANGED',
        preview: ItemsAdditionPreview(
          currency: existingOrder.currency ?? 'PYG',
          previousTotal: previousTotal,
          addedSubtotal: added,
          newTotal: newTotal,
          version: currentVersion,
        ),
      );
    }
    final paymentMethod = payment?.method ?? existingOrder.paymentMethod;
    final cashAmount = payment == null
        ? existingOrder.cashAmount
        : payment.cashAmount?.toDouble();
    if (paymentMethod == OrderPaymentMethod.cash &&
        cashAmount != null &&
        cashAmount < newTotal) {
      throw OrderCreationException(
        'El efectivo debe cubrir el total.',
        failure: OrderCreationFailure.cashAmountTooLow,
        statusCode: 400,
        code: 'CASH_AMOUNT_TOO_LOW',
        requiredTotal: newTotal,
      );
    }

    _orders[orderIndex] = OrderDetail(
      id: existingOrder.id,
      status: existingOrder.status,
      items: List<OrderDetailItem>.unmodifiable(lines),
      version: currentVersion + 1,
      fulfillmentType: existingOrder.fulfillmentType,
      totalAmount: newTotal.toDouble(),
      currency: existingOrder.currency,
      merchantName: existingOrder.merchantName,
      merchantId: existingOrder.merchantId,
      address: existingOrder.address,
      deliveryLocation: existingOrder.deliveryLocation,
      notes: existingOrder.notes,
      createdAt: existingOrder.createdAt,
      updatedAt: DateTime.now().toUtc(),
      estimatedDeliveryAt: existingOrder.estimatedDeliveryAt,
      deliveryFee: existingOrder.deliveryFee,
      subtotal: existingOrder.deliveryFee == null
          ? null
          : newTotal - existingOrder.deliveryFee!,
      paymentMethod: paymentMethod,
      cashAmount: cashAmount,
      paymentStatus: _paymentStatus(
        paymentMethod,
        cashAmount,
        newTotal.toDouble(),
      ),
      contactPhone: existingOrder.contactPhone,
      addressReference: existingOrder.addressReference,
    );

    return OrderCreationResult(
      orderId: existingOrder.id,
      status: existingOrder.status,
      version: currentVersion + 1,
      totalAmount: newTotal.toDouble(),
      order: _orders[orderIndex],
    );
  }

  @override
  Future<OrderDetail> updateOrderPayment({
    required String orderId,
    required int expectedVersion,
    required OrderPaymentSelection payment,
  }) async {
    await Future<void>.delayed(artificialDelay);
    final index = _orders.indexWhere((order) => order.id == orderId);
    if (index < 0) {
      throw const OrderCreationException(
        'No se encontró el pedido solicitado.',
        failure: OrderCreationFailure.notUpdatable,
      );
    }
    final order = _orders[index];
    if ((order.version ?? 0) != expectedVersion) {
      throw const OrderCreationException(
        'El pedido cambió. Actualízalo e intenta nuevamente.',
        failure: OrderCreationFailure.versionConflict,
      );
    }
    final cash = payment.cashAmount?.toDouble();
    final total = order.totalAmount;
    if (payment.method == OrderPaymentMethod.cash &&
        cash != null &&
        total != null &&
        cash < total) {
      throw OrderCreationException(
        'El efectivo debe cubrir el total.',
        failure: OrderCreationFailure.cashAmountTooLow,
        statusCode: 400,
        code: 'CASH_AMOUNT_TOO_LOW',
        requiredTotal: total,
      );
    }
    final updated = OrderDetail(
      id: order.id,
      status: order.status,
      items: order.items,
      version: (order.version ?? 0) + 1,
      fulfillmentType: order.fulfillmentType,
      totalAmount: total,
      currency: order.currency,
      merchantName: order.merchantName,
      merchantId: order.merchantId,
      address: order.address,
      deliveryLocation: order.deliveryLocation,
      notes: order.notes,
      createdAt: order.createdAt,
      updatedAt: DateTime.now().toUtc(),
      isCustom: order.isCustom,
      customRequest: order.customRequest,
      estimatedDeliveryCost: order.estimatedDeliveryCost,
      estimatedDeliveryAt: order.estimatedDeliveryAt,
      priceStatus: order.priceStatus,
      subtotal: order.subtotal,
      deliveryFee: order.deliveryFee,
      paymentMethod: payment.method,
      cashAmount: payment.method == OrderPaymentMethod.cash ? cash : null,
      changeDue: cash != null && total != null && cash >= total
          ? cash - total
          : null,
      paymentStatus: _paymentStatus(payment.method, cash, total),
      contactPhone: order.contactPhone,
      addressReference: order.addressReference,
    );
    _orders[index] = updated;
    return updated;
  }

  @override
  Future<OrderListPage> listOrdersPage({
    required OrderListScope scope,
    String? cursor,
    int limit = 20,
  }) async {
    await Future<void>.delayed(artificialDelay);
    bool inScope(OrderDetail order) {
      final terminal = const <String>{
        'DELIVERED',
        'CANCELED',
        'CANCELLED',
      }.contains(order.status.toUpperCase());
      return switch (scope) {
        OrderListScope.active => !terminal,
        OrderListScope.history => terminal,
        OrderListScope.all => true,
      };
    }

    final sorted = _orders.where(inScope).toList()
      ..sort((a, b) {
        final byDate = (b.createdAt ?? DateTime(0)).compareTo(
          a.createdAt ?? DateTime(0),
        );
        return byDate != 0 ? byDate : b.id.compareTo(a.id);
      });
    var start = 0;
    if (cursor != null) {
      final index = sorted.indexWhere((order) => order.id == cursor);
      start = index < 0 ? sorted.length : index + 1;
    }
    final page = sorted.skip(start).take(limit).toList(growable: false);
    final hasMore = start + page.length < sorted.length;
    return OrderListPage(
      orders: page.map(_toSummary).toList(growable: false),
      nextCursor: hasMore && page.isNotEmpty ? page.last.id : null,
      hasMore: hasMore,
    );
  }

  OrderSummary _toSummary(OrderDetail order) => OrderSummary(
    id: order.id,
    status: order.status,
    itemsCount: order.items.length,
    fulfillmentType: order.fulfillmentType,
    totalAmount: order.totalAmount,
    currency: order.currency,
    merchantName: order.merchantName,
    merchantId: order.merchantId,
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
    hasServiceItems: order.items.any((item) => item.isService),
  );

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
        normalized == 'PLACED' ||
        normalized == 'CONFIRMED';
  }
}
