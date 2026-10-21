import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/config/app_env.dart';
import '../../../../core/network/problem_details.dart';
import '../../../../core/utils/api_datetime.dart';
import '../../domain/entities/courier_location.dart';
import '../../domain/entities/custom_delivery_request.dart';
import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/order_amounts.dart';
import '../../domain/entities/order_creation_attempt.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/entities/order_list_page.dart';
import '../../domain/entities/operational_message.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/repositories/orders_repository.dart';
import '../operational_message_error_mapper.dart';
import '../order_amounts_mapper.dart';

class ApiOrdersRepository implements OrdersRepository {
  ApiOrdersRepository({required Dio dio, this.baseUrl = AppEnv.ordersBaseUrl})
    : _dio = dio;

  final Dio _dio;
  final String baseUrl;

  @override
  Future<CatalogQuote> quoteCatalogOrder({
    required String merchantId,
    required OrderFulfillmentType fulfillmentType,
    required List<OrderItemInput> items,
  }) async {
    if (items.isEmpty) {
      throw const OrderCreationException(
        'Selecciona al menos un ítem.',
        failure: OrderCreationFailure.validation,
      );
    }
    try {
      final response = await _dio.post<Object?>(
        '$baseUrl/orders/quote',
        data: <String, Object?>{
          'merchantId': _intOrString(merchantId),
          'fulfillmentType': fulfillmentType.apiValue,
          // Only identity and quantity: prices always come from the server.
          'items': <Map<String, Object?>>[
            for (final item in items)
              {
                'productId': _intOrString(item.productId),
                'quantity': item.quantity,
              },
          ],
        },
        options: Options(
          headers: const <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );
      final quote = catalogQuoteFromJson(_extractObject(response.data));
      if (quote == null) {
        throw const OrderCreationException(
          'No pudimos leer el total del pedido. Intenta nuevamente.',
          failure: OrderCreationFailure.server,
        );
      }
      return quote;
    } on DioException catch (error) {
      throw _orderCreationException(error, isUpdatingOrder: false);
    }
  }

  @override
  Future<CustomDeliveryQuote> quoteCustomOrder({
    required CustomDeliveryLocation origin,
    required CustomDeliveryLocation destination,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '$baseUrl/orders/custom/quote',
        data: <String, Object?>{
          'origin': origin.toJson(),
          'destination': destination.toJson(),
        },
        options: Options(
          headers: const <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );
      final json = _extractObject(response.data);
      final cost = json == null
          ? null
          : parseApiAmount(json['estimatedDeliveryCost']);
      if (json == null || cost == null) {
        throw const OrderCreationException(
          'No pudimos estimar el envío.',
          failure: OrderCreationFailure.server,
        );
      }
      return CustomDeliveryQuote(
        estimatedDeliveryCost: cost,
        currency: _readString(json, const ['currency']) ?? 'PYG',
        distanceKm: parseApiAmount(json['distanceKm']),
      );
    } on DioException catch (error) {
      throw _orderCreationException(error, isUpdatingOrder: false);
    }
  }

  @override
  Future<OrderCreationResult> submitOrderCreation(
    OrderCreationAttempt attempt,
  ) async {
    try {
      final response = await _dio.post<Object?>(
        '$baseUrl${attempt.kind.path}',
        data: attempt.payload,
        options: Options(
          headers: <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
            'Idempotency-Key': attempt.idempotencyKey,
          },
        ),
      );
      final result = _mapOrderCreationResult(
        response.data,
        isReplay: response.headers.value('x-idempotent-replay') == 'true',
      );
      if (result.orderId?.trim().isNotEmpty != true) {
        // A 2xx without an id cannot be shown or tracked: keep the attempt
        // and reconcile instead of offering another purchase.
        throw const OrderCreationException(
          'El pedido fue enviado, pero no recibimos su identificador.',
          failure: OrderCreationFailure.server,
        );
      }
      return result;
    } on DioException catch (error) {
      throw _orderCreationException(error, isUpdatingOrder: false);
    }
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
    if (items.isEmpty) {
      throw const OrderCreationException(
        'Selecciona al menos un ítem.',
        failure: OrderCreationFailure.validation,
      );
    }

    final payload = <String, Object?>{
      'expectedVersion': expectedVersion,
      'items': <Map<String, Object?>>[
        for (final item in items)
          {
            'productId': _intOrString(item.productId),
            'quantity': item.quantity,
            'unitPrice': ?item.unitPrice,
          },
      ],
      if (acceptedTotal != null)
        'acceptedAmounts': <String, Object?>{
          'total': acceptedTotal,
          'currency': ?acceptedCurrency,
        },
      ...?payment?.toPayload(),
    };

    try {
      final response = await _dio.patch<Object?>(
        '$baseUrl/orders/${Uri.encodeComponent(orderId)}/items',
        data: payload,
        options: Options(
          headers: <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );

      final mappedResult = _mapOrderCreationResult(response.data);
      final resolvedOrderId = mappedResult.orderId?.trim();
      if (resolvedOrderId != null && resolvedOrderId.isNotEmpty) {
        return mappedResult;
      }
      return OrderCreationResult(
        orderId: orderId,
        status: mappedResult.status,
        estimatedDeliveryAt: mappedResult.estimatedDeliveryAt,
        totalAmount: mappedResult.totalAmount,
        version: mappedResult.version,
      );
    } on DioException catch (error) {
      throw _orderCreationException(error, isUpdatingOrder: true);
    }
  }

  @override
  Future<OrderDetail> updateOrderPayment({
    required String orderId,
    required int expectedVersion,
    required OrderPaymentSelection payment,
  }) async {
    try {
      final response = await _dio.patch<Object?>(
        '$baseUrl/orders/${Uri.encodeComponent(orderId)}/payment',
        data: <String, Object?>{
          'expectedVersion': expectedVersion,
          ...payment.toPayload(),
        },
        options: Options(
          headers: const <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );
      final detail = _mapOrderDetail(_extractObject(response.data));
      if (detail == null) {
        throw const OrderCreationException(
          'No pudimos confirmar el cambio de pago. Actualiza el pedido.',
          failure: OrderCreationFailure.server,
        );
      }
      return detail;
    } on DioException catch (error) {
      throw _orderCreationException(error, isUpdatingOrder: true);
    }
  }

  @override
  Future<OrderListPage> listOrdersPage({
    required OrderListScope scope,
    String? cursor,
    int limit = 20,
  }) async {
    try {
      final response = await _listOrdersResponse(
        scope: scope,
        cursor: cursor,
        limit: limit,
      );
      final orders = _extractItems(
        response.data,
      ).map(_mapOrderSummary).whereType<OrderSummary>().toList(growable: false);
      final root = _asMap(response.data);
      final nextCursor = root == null
          ? null
          : _readString(root, const ['nextCursor']);
      final hasMore = root?['hasMore'] == true && nextCursor != null;
      return OrderListPage(
        orders: orders,
        nextCursor: hasMore ? nextCursor : null,
        hasMore: hasMore,
      );
    } on DioException catch (error) {
      throw OrderHistoryException(_resolveOrderHistoryError(error));
    }
  }

  @override
  Future<OrderDetail> getOrderDetail({required String orderId}) async {
    try {
      final response = await _getOrderDetailResponse(orderId: orderId);

      final orderJson = _extractObject(response.data);
      final detail = _mapOrderDetail(orderJson);
      if (detail == null) {
        throw const OrderHistoryException(
          'No se pudo leer el detalle del pedido.',
        );
      }
      return detail;
    } on DioException catch (error) {
      throw OrderHistoryException(_resolveOrderHistoryError(error));
    } on OrderHistoryException {
      rethrow;
    } catch (_) {
      throw const OrderHistoryException(
        'No se pudo leer el detalle del pedido.',
      );
    }
  }

  @override
  Future<OrderDetail> cancelOrder({
    required String orderId,
    required int expectedVersion,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '$baseUrl/orders/$orderId/cancel',
        data: <String, Object?>{'expectedVersion': expectedVersion},
        options: Options(
          headers: const <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );
      final detail = _mapOrderDetail(_extractObject(response.data));
      if (detail == null) {
        throw const OrderCancellationException(
          'No pudimos confirmar la cancelación. Actualiza el pedido.',
        );
      }
      return detail;
    } on DioException catch (error) {
      throw _orderCancellationException(error);
    }
  }

  OrderCancellationException _orderCancellationException(DioException error) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (statusCode == null) {
      return const OrderCancellationException(
        'No pudimos conectarnos. Revisa tu conexión e intenta nuevamente.',
        failure: OrderCancellationFailure.network,
      );
    }
    if (statusCode == 409) {
      final reason =
          '${problem?.title ?? ''} ${problem?.extensions['code'] ?? ''}'
              .toLowerCase();
      // "Order cannot be canceled" and "Invalid transition" mean the order
      // moved past PLACED; "Version conflict" only means it changed.
      return OrderCancellationException(
        OrderCancellationException.notCancelableMessage,
        failure: reason.contains('version')
            ? OrderCancellationFailure.versionConflict
            : OrderCancellationFailure.notCancelable,
      );
    }
    return switch (statusCode) {
      403 => const OrderCancellationException(
        'Este pedido no se puede cancelar desde tu cuenta.',
        failure: OrderCancellationFailure.forbidden,
      ),
      404 => const OrderCancellationException(
        'No encontramos este pedido.',
        failure: OrderCancellationFailure.notFound,
      ),
      429 => const OrderCancellationException(
        'Demasiados intentos. Espera un momento y vuelve a intentar.',
        failure: OrderCancellationFailure.rateLimited,
      ),
      _ => const OrderCancellationException(
        'No pudimos cancelar el pedido. Intenta nuevamente.',
      ),
    };
  }

  @override
  Future<OperationalMessagePage> listOperationalMessages({
    required String orderId,
    int limit = 20,
    String? cursor,
  }) async {
    final normalizedOrderId = orderId.trim();
    final normalizedCursor = cursor?.trim();
    if (normalizedOrderId.isEmpty || limit < 1 || limit > 100) {
      throw const OperationalMessageException(
        'La solicitud de mensajes no es válida.',
        failure: OperationalMessageFailure.validation,
      );
    }
    if (normalizedCursor != null &&
        normalizedCursor.isNotEmpty &&
        (int.tryParse(normalizedCursor) ?? 0) < 1) {
      throw const OperationalMessageException(
        'La página solicitada no es válida.',
        failure: OperationalMessageFailure.validation,
      );
    }

    try {
      final response = await _dio.get<Object?>(
        '$baseUrl/orders/${Uri.encodeComponent(normalizedOrderId)}/messages',
        queryParameters: <String, Object>{
          'limit': limit,
          if (normalizedCursor != null && normalizedCursor.isNotEmpty)
            'cursor': normalizedCursor,
        },
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
      return OperationalMessagePage.fromJson(response.data);
    } on DioException catch (error) {
      throw operationalMessageExceptionFromDio(error);
    } on FormatException {
      throw const OperationalMessageException(
        'No pudimos leer el historial de mensajes.',
        failure: OperationalMessageFailure.unknown,
      );
    }
  }

  @override
  Future<OperationalMessage> sendOperationalMessage({
    required String orderId,
    required OperationalMessageType type,
    String? text,
  }) async {
    final normalizedOrderId = orderId.trim();
    final normalizedText = text?.trim();
    if (normalizedOrderId.isEmpty) {
      throw const OperationalMessageException(
        'No se pudo identificar el pedido.',
        failure: OperationalMessageFailure.validation,
      );
    }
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

    try {
      final response = await _dio.post<Object?>(
        '$baseUrl/orders/${Uri.encodeComponent(normalizedOrderId)}/messages',
        data: <String, Object?>{
          'type': type.apiValue,
          if (type.requiresText) 'text': normalizedText,
        },
        options: Options(
          headers: <String, String>{
            'Accept': apiAcceptHeader,
            'Content-Type': apiJsonMediaType,
          },
        ),
      );
      final messagePayload = _extractObject(response.data);
      if (messagePayload == null) {
        throw const FormatException('Missing operational message payload.');
      }
      return OperationalMessage.fromJson(messagePayload);
    } on DioException catch (error) {
      throw operationalMessageExceptionFromDio(error);
    } on FormatException {
      throw const OperationalMessageException(
        'No pudimos leer el mensaje enviado.',
        failure: OperationalMessageFailure.unknown,
      );
    }
  }

  @override
  Future<CourierLocation?> getCourierLocation({required String orderId}) async {
    try {
      final response = await _dio.get<Object?>(
        '$baseUrl/orders/$orderId/courier-location',
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
      final responseJson = _asMap(response.data);
      final rawLocation = responseJson?['data'];
      if (rawLocation == null) return null;

      final location = courierLocationFromJson(rawLocation);
      if (location == null) {
        throw const CourierLocationException(
          'No se pudieron leer los datos de ubicación del repartidor.',
        );
      }
      return location;
    } on DioException catch (error) {
      throw CourierLocationException(_resolveOrderHistoryError(error));
    } on CourierLocationException {
      rethrow;
    } catch (_) {
      throw const CourierLocationException(
        'No se pudo obtener la ubicación del repartidor.',
      );
    }
  }

  Future<Response<Object?>> _listOrdersResponse({
    required OrderListScope scope,
    required int limit,
    String? cursor,
  }) async {
    Map<String, Object> query(String expand) => <String, Object>{
      'roleScope': 'customer',
      'scope': scope.apiValue,
      'limit': limit,
      'expand': expand,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    };
    try {
      return await _dio.get<Object?>(
        '$baseUrl/orders',
        queryParameters: query('customer,merchant,courier'),
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
    } on DioException catch (error) {
      if (!_supportsExpandedOrdersQuery(error)) rethrow;
      return _dio.get<Object?>(
        '$baseUrl/orders',
        queryParameters: query('merchant'),
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
    }
  }

  Future<Response<Object?>> _getOrderDetailResponse({
    required String orderId,
  }) async {
    try {
      return await _dio.get<Object?>(
        '$baseUrl/orders/$orderId',
        queryParameters: const <String, Object>{
          'expand': 'customer,merchant,courier',
        },
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
    } on DioException catch (error) {
      if (!_supportsExpandedOrdersQuery(error)) rethrow;
      return _dio.get<Object?>(
        '$baseUrl/orders/$orderId',
        options: Options(headers: const {'Accept': apiAcceptHeader}),
      );
    }
  }

  bool _supportsExpandedOrdersQuery(DioException error) {
    final statusCode = resolveErrorStatusCode(
      error,
      details: error.problemDetails,
    );
    return statusCode == 400 || statusCode == 404 || statusCode == 422;
  }

  Object _intOrString(String value) {
    final trimmedValue = value.trim();
    return int.tryParse(trimmedValue) ?? trimmedValue;
  }

  OrderCreationResult _mapOrderCreationResult(
    Object? payload, {
    bool isReplay = false,
  }) {
    final json = _extractObject(payload);
    if (json == null) {
      return OrderCreationResult(isReplay: isReplay);
    }

    return OrderCreationResult(
      orderId: _readString(json, const ['id', 'orderId', 'order_id']),
      status: _readString(json, const ['status', 'orderStatus']),
      version: _readInt(json, const ['version']),
      estimatedDeliveryCost: _readDouble(json, const ['estimatedDeliveryCost']),
      estimatedDeliveryAt: _readDateTime(json, const [
        'estimatedDeliveryAt',
        'estimated_delivery_at',
      ]),
      totalAmount: _readDouble(json, const ['total', 'totalAmount']),
      priceStatus: _readString(json, const ['priceStatus']),
      currency: _readString(json, const ['currency']),
      isReplay: isReplay,
      order: _mapOrderDetail(json),
    );
  }

  OrderSummary? _mapOrderSummary(Object? value) {
    final json = _asMap(value);
    if (json == null) return null;

    final id = _readString(json, const ['id', 'orderId', 'order_id']);
    if (id == null) return null;

    final items = _readItems(json);
    final customRequest = _readCustomDeliveryRequest(json['customRequest']);
    final isCustom =
        _readString(json, const ['orderType'])?.toUpperCase() == 'CUSTOM';
    final itemsCount =
        _readInt(json, const ['itemsCount', 'itemCount', 'totalItems']) ??
        (isCustom ? 1 : items.length);
    final merchant = _asMap(json['merchant']);
    final metadata = _asJsonMap(json['metadata']);
    final merchantMetadata = _asJsonMap(merchant?['metadata']);

    return OrderSummary(
      id: id,
      status: _readString(json, const ['status', 'orderStatus']) ?? 'PENDING',
      itemsCount: itemsCount,
      fulfillmentType: _readFulfillmentType(json),
      totalAmount: _readDouble(json, const [
        'total',
        'totalAmount',
        'amount',
        'orderTotal',
      ]),
      currency: _readString(json, const ['currency', 'orderCurrency']),
      merchantName:
          customRequest?.origin.label ??
          _readString(json, const [
            'merchantName',
            'commerceName',
            'storeName',
          ]) ??
          (merchant == null
              ? null
              : _readString(merchant, const ['name', 'merchantName'])),
      merchantImageUrl:
          _readMerchantImageUrlFromMap(merchantMetadata) ??
          _readImageUrlValue(merchant?['metadata']) ??
          _readMerchantImageUrlFromMap(metadata) ??
          _readImageUrlValue(json['metadata']) ??
          _readMerchantImageUrlFromMap(json) ??
          _readMerchantImageUrlFromMap(merchant),
      productImageUrls: _readOrderItemImageUrls(items),
      createdAt: _readDateTime(json, const [
        'createdAt',
        'created_at',
        'createdOn',
        'date',
      ]),
      updatedAt: _readDateTime(json, const ['updatedAt', 'updated_at']),
      version: _readInt(json, const ['version']),
      isCustom: isCustom,
      productDescription: customRequest?.productDescription,
      estimatedDeliveryCost: _readDouble(json, const ['estimatedDeliveryCost']),
      estimatedDeliveryAt: _readDateTime(json, const [
        'estimatedDeliveryAt',
        'estimated_delivery_at',
      ]),
      priceStatus: _readString(json, const ['priceStatus']),
      merchantId:
          _readString(json, const ['merchantId', 'commerceId']) ??
          (merchant == null
              ? null
              : _readString(merchant, const ['id', 'merchantId'])),
      hasServiceItems: items.any((item) {
        final line = _asMap(item);
        return line != null &&
            _readString(line, const ['type'])?.toUpperCase() == 'SERVICE';
      }),
    );
  }

  OrderDetail? _mapOrderDetail(Object? value) {
    final json = _asMap(value);
    if (json == null) return null;

    final id = _readString(json, const ['id', 'orderId', 'order_id']);
    if (id == null) return null;
    final merchant = _asMap(json['merchant']);
    final customRequest = _readCustomDeliveryRequest(json['customRequest']);
    final isCustom =
        _readString(json, const ['orderType'])?.toUpperCase() == 'CUSTOM';
    final resolvedAddress = _readString(json, const [
      'address',
      'deliveryAddress',
    ]);
    final resolvedDeliveryLocation = customRequest == null
        ? _readDeliveryLocation(json, fallbackAddress: resolvedAddress)
        : DeliveryLocation(
            latitude: customRequest.destination.latitude,
            longitude: customRequest.destination.longitude,
            addressLabel: customRequest.destination.address ?? resolvedAddress,
            source: DeliveryLocationSource.mapPin,
          );

    final items = _readItems(
      json,
    ).map(_mapOrderItem).whereType<OrderDetailItem>().toList(growable: false);
    final total =
        _readDouble(json, const [
          'total',
          'totalAmount',
          'amount',
          'orderTotal',
        ]) ??
        _calculateTotal(items);

    return OrderDetail(
      id: id,
      status: _readString(json, const ['status', 'orderStatus']) ?? 'PENDING',
      items: items,
      version: _readInt(json, const ['version']),
      fulfillmentType: _readFulfillmentType(json),
      totalAmount: total,
      currency: _readString(json, const ['currency', 'orderCurrency']),
      merchantName:
          customRequest?.origin.label ??
          _readString(json, const [
            'merchantName',
            'commerceName',
            'storeName',
          ]) ??
          (merchant == null
              ? null
              : _readString(merchant, const ['name', 'merchantName'])),
      merchantId:
          _readString(json, const ['merchantId', 'commerceId']) ??
          (merchant == null
              ? null
              : _readString(merchant, const ['id', 'merchantId'])),
      address: resolvedAddress ?? resolvedDeliveryLocation?.addressLabel,
      deliveryLocation: resolvedDeliveryLocation,
      notes: _readString(json, const ['notes', 'note', 'comment']),
      createdAt: _readDateTime(json, const [
        'createdAt',
        'created_at',
        'createdOn',
        'date',
      ]),
      updatedAt: _readDateTime(json, const ['updatedAt', 'updated_at']),
      isCustom: isCustom,
      customRequest: customRequest,
      estimatedDeliveryCost: _readDouble(json, const ['estimatedDeliveryCost']),
      estimatedDeliveryAt: _readDateTime(json, const [
        'estimatedDeliveryAt',
        'estimated_delivery_at',
      ]),
      priceStatus: _readString(json, const ['priceStatus']),
      subtotal: _readDouble(json, const ['subtotal']),
      deliveryFee: _readDouble(json, const ['deliveryFee']),
      paymentMethod: orderPaymentMethodFromRaw(json['paymentMethod']),
      cashAmount: _readDouble(json, const ['cashAmount']),
      changeDue: _readDouble(json, const ['changeDue']),
      paymentStatus: orderPaymentStatusFromRaw(json['paymentStatus']),
      // The order's own contact wins over the custom request copy.
      contactPhone:
          _readString(json, const ['contactPhone']) ??
          customRequest?.contactPhone,
      addressReference: _readString(json, const ['addressReference']),
    );
  }

  CustomDeliveryRequest? _readCustomDeliveryRequest(Object? value) {
    final json = _asMap(value);
    if (json == null) return null;
    final origin = _readCustomLocation(json['origin']);
    final destination = _readCustomLocation(json['destination']);
    final productDescription = _readString(json, const ['productDescription']);
    final contactPhone = _readString(json, const ['contactPhone']);
    if (origin == null ||
        destination == null ||
        productDescription == null ||
        contactPhone == null) {
      return null;
    }
    return CustomDeliveryRequest(
      origin: origin,
      productDescription: productDescription,
      destination: destination,
      contactPhone: contactPhone,
    );
  }

  CustomDeliveryLocation? _readCustomLocation(Object? value) {
    final json = _asMap(value);
    if (json == null) return null;
    final latitude = _readDouble(json, const ['latitude', 'lat']);
    final longitude = _readDouble(json, const ['longitude', 'lng']);
    if (latitude == null || longitude == null) return null;
    return CustomDeliveryLocation(
      latitude: latitude,
      longitude: longitude,
      label: _readString(json, const ['label']),
      address: _readString(json, const ['address']),
    );
  }

  OrderDetailItem? _mapOrderItem(Object? value) {
    final json = _asMap(value);
    if (json == null) return null;

    final productId = _readString(json, const [
      'productId',
      'product_id',
      'id',
    ]);
    if (productId == null) return null;

    final quantity = _readInt(json, const ['quantity', 'qty', 'count']) ?? 1;
    final unitPrice = _readDouble(json, const [
      'unitPrice',
      'price',
      'unit_amount',
    ]);
    final lineTotal =
        _readDouble(json, const ['lineTotal', 'total', 'subtotal', 'amount']) ??
        (unitPrice == null ? null : unitPrice * quantity);

    return OrderDetailItem(
      productId: productId,
      productName:
          _readString(json, const ['productName', 'name', 'title']) ??
          productId,
      quantity: quantity,
      unitPrice: unitPrice,
      lineTotal: lineTotal,
      lineId: _readString(json, const ['lineId']),
      itemType: _readString(json, const ['type'])?.toUpperCase(),
    );
  }

  double? _calculateTotal(List<OrderDetailItem> items) {
    double total = 0;
    bool hasAmount = false;
    for (final item in items) {
      final lineTotal = item.lineTotal;
      if (lineTotal == null) continue;
      hasAmount = true;
      total += lineTotal;
    }
    if (!hasAmount) return null;
    return total;
  }

  DeliveryLocation? _readDeliveryLocation(
    Map<String, dynamic> json, {
    String? fallbackAddress,
  }) {
    final metadata = _asJsonMap(json['metadata']);
    final candidates = <Map<String, dynamic>>[];

    void addCandidate(Object? value) {
      final map = _asMap(value);
      if (map != null) {
        candidates.add(map);
      }
    }

    addCandidate(json['deliveryLocation']);
    addCandidate(json['delivery_location']);
    addCandidate(json['location']);
    addCandidate(json['coordinates']);
    addCandidate(json['deliveryCoordinates']);
    if (metadata != null) {
      addCandidate(metadata['deliveryLocation']);
      addCandidate(metadata['location']);
      addCandidate(metadata['coordinates']);
    }

    double? latitude;
    double? longitude;
    double? accuracyMeters;
    String? address;
    String? source;
    DateTime? capturedAt;

    for (final candidate in candidates) {
      latitude ??= _readDouble(candidate, const ['latitude', 'lat']);
      longitude ??= _readDouble(candidate, const [
        'longitude',
        'lng',
        'lon',
        'long',
      ]);
      accuracyMeters ??= _readDouble(candidate, const [
        'accuracyMeters',
        'accuracy',
        'accuracy_meters',
      ]);
      address ??= _readString(candidate, const [
        'address',
        'displayAddress',
        'display_address',
        'label',
      ]);
      source ??= _readString(candidate, const ['source', 'provider']);
      capturedAt ??= _readDateTime(candidate, const [
        'capturedAt',
        'captured_at',
        'timestamp',
        'createdAt',
      ]);
    }

    latitude ??= _readDouble(json, const ['latitude', 'lat']);
    longitude ??= _readDouble(json, const ['longitude', 'lng', 'lon', 'long']);
    accuracyMeters ??= _readDouble(json, const [
      'accuracyMeters',
      'locationAccuracy',
      'accuracy',
    ]);
    source ??= _readString(json, const [
      'deliveryLocationSource',
      'locationSource',
    ]);
    capturedAt ??= _readDateTime(json, const [
      'capturedAt',
      'captured_at',
      'locationCapturedAt',
    ]);

    if (latitude == null || longitude == null) {
      return null;
    }
    if (!_isValidCoordinate(latitude, min: -90, max: 90) ||
        !_isValidCoordinate(longitude, min: -180, max: 180)) {
      return null;
    }

    final resolvedAddress = address?.trim();
    return DeliveryLocation(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      addressLabel: resolvedAddress == null || resolvedAddress.isEmpty
          ? fallbackAddress
          : resolvedAddress,
      source: deliveryLocationSourceFromRaw(source),
      capturedAt: capturedAt,
    );
  }

  bool _isValidCoordinate(
    double coordinate, {
    required double min,
    required double max,
  }) {
    return coordinate.isFinite && coordinate >= min && coordinate <= max;
  }

  OrderFulfillmentType _readFulfillmentType(Map<String, dynamic> json) {
    final fulfillment = _asMap(json['fulfillment']);
    final metadata = _asJsonMap(json['metadata']);
    final rawFulfillmentType =
        _readString(json, const [
          'fulfillmentType',
          'fulfillment_type',
          'orderFulfillmentType',
          'order_fulfillment_type',
        ]) ??
        (fulfillment == null
            ? null
            : _readString(fulfillment, const ['type', 'fulfillmentType'])) ??
        (metadata == null
            ? null
            : _readString(metadata, const ['fulfillmentType']));
    return orderFulfillmentTypeFromRaw(rawFulfillmentType);
  }

  OrderCreationException _orderCreationException(
    DioException error, {
    required bool isUpdatingOrder,
  }) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    final code = problem?.extensions['code']?.toString().trim().toUpperCase();
    final failure = _creationFailure(problem, statusCode, code);
    final isAvailabilityConflict =
        failure == OrderCreationFailure.unavailableProducts;
    return OrderCreationException(
      _creationMessage(
        error,
        failure: failure,
        isUpdatingOrder: isUpdatingOrder,
      ),
      failure: failure,
      statusCode: statusCode,
      code: code,
      unavailableProductIds: isAvailabilityConflict
          ? _readUnavailableProductIds(problem)
          : const <String>[],
      quote: catalogQuoteFromJson(_asMap(problem?.extensions['quote'])),
      preview: itemsAdditionPreviewFromJson(
        _asMap(problem?.extensions['preview']),
      ),
      allowedFulfillmentTypes: _readAllowedFulfillmentTypes(problem),
      requiredTotal: parseApiAmount(problem?.extensions['total']),
    );
  }

  OrderCreationFailure _creationFailure(
    ProblemDetails? problem,
    int? statusCode,
    String? code,
  ) {
    // No status: timeout, lost connection or lost response.
    if (statusCode == null) return OrderCreationFailure.network;
    final title = (problem?.title ?? '').toLowerCase();
    switch (code) {
      case 'ORDER_AMOUNTS_CHANGED':
        return OrderCreationFailure.amountsChanged;
      case 'ACCEPTED_AMOUNTS_REQUIRED':
        return OrderCreationFailure.acceptedAmountsRequired;
      case 'MERCHANT_CLOSED':
        return OrderCreationFailure.merchantClosed;
      case 'MERCHANT_NOT_FOUND':
        return OrderCreationFailure.merchantUnavailable;
      case 'FULFILLMENT_TYPE_NOT_ALLOWED':
      case 'FULFILLMENT_TYPES_INCOMPATIBLE':
        return OrderCreationFailure.fulfillmentNotAllowed;
      case 'PRODUCT_FULFILLMENT_MODE_INVALID':
        return OrderCreationFailure.invalidFulfillmentMode;
      case 'CURRENCY_NOT_SUPPORTED':
        return OrderCreationFailure.currencyNotSupported;
      case 'CASH_AMOUNT_TOO_LOW':
        return OrderCreationFailure.cashAmountTooLow;
      case 'PAYMENT_NOT_UPDATABLE':
        return OrderCreationFailure.notUpdatable;
    }
    if (_isUnavailableProductsProblem(problem, statusCode)) {
      return OrderCreationFailure.unavailableProducts;
    }
    if (statusCode == 409) {
      // The idempotency middleware answers without a `code` (contract gap
      // reported to the API); its titles are stable.
      if (title.contains('duplicate idempotency key')) {
        return OrderCreationFailure.inProgress;
      }
      if (title.contains('idempotency conflict')) {
        return OrderCreationFailure.idempotencyConflict;
      }
      if (title.contains('version conflict')) {
        return OrderCreationFailure.versionConflict;
      }
      if (title.contains('incompatible fulfillment')) {
        return OrderCreationFailure.fulfillmentNotAllowed;
      }
      if (title.contains('cannot be updated')) {
        return OrderCreationFailure.notUpdatable;
      }
      return OrderCreationFailure.unknown;
    }
    if (statusCode == 400 && title.contains('cash amount too low')) {
      return OrderCreationFailure.cashAmountTooLow;
    }
    return switch (statusCode) {
      400 || 422 => OrderCreationFailure.validation,
      428 => OrderCreationFailure.acceptedAmountsRequired,
      401 => OrderCreationFailure.unauthorized,
      403 => OrderCreationFailure.forbidden,
      404 => OrderCreationFailure.notUpdatable,
      429 => OrderCreationFailure.rateLimited,
      >= 500 => OrderCreationFailure.server,
      _ => OrderCreationFailure.unknown,
    };
  }

  List<OrderFulfillmentType> _readAllowedFulfillmentTypes(
    ProblemDetails? problem,
  ) {
    final raw = problem?.extensions['allowedFulfillmentTypes'];
    if (raw is! List) return const <OrderFulfillmentType>[];
    return <OrderFulfillmentType>[
      for (final value in raw) orderFulfillmentTypeFromRaw(value?.toString()),
    ];
  }

  String _creationMessage(
    DioException error, {
    required OrderCreationFailure failure,
    required bool isUpdatingOrder,
  }) {
    switch (failure) {
      case OrderCreationFailure.amountsChanged:
        return 'Los importes cambiaron. Revisa el nuevo total y confírmalo para continuar.';
      case OrderCreationFailure.acceptedAmountsRequired:
        return 'Confirma el total actualizado antes de enviar.';
      case OrderCreationFailure.merchantClosed:
        return 'El comercio no está recibiendo pedidos en este momento. Tu carrito se conserva.';
      case OrderCreationFailure.merchantUnavailable:
        return 'El comercio ya no está disponible. Tu carrito se conserva.';
      case OrderCreationFailure.invalidFulfillmentMode:
        return 'Algún ítem tiene una modalidad que el comercio debe corregir. Quítalo del carrito para continuar.';
      case OrderCreationFailure.currencyNotSupported:
        return 'Solo se aceptan pedidos en guaraníes. Quita los ítems en otra moneda.';
      case OrderCreationFailure.inProgress:
        return 'Tu pedido todavía se está procesando. Espera un momento y verifica nuevamente.';
      case OrderCreationFailure.idempotencyConflict:
        return 'No pudimos confirmar tu pedido anterior. Revisa tus pedidos antes de continuar.';
      case OrderCreationFailure.network:
        return isUpdatingOrder
            ? 'No se pudo conectar con el servidor de pedidos.'
            : 'No pudimos confirmar si tu pedido se creó. Verifícalo antes de volver a comprar.';
      case OrderCreationFailure.unavailableProducts:
        return isUpdatingOrder
            ? 'Algunos productos seleccionados ya no están disponibles. Actualiza el carrito y elimínalos o reemplázalos para continuar.'
            : 'Algunos productos de tu carrito ya no están disponibles. Actualiza el carrito y elimínalos o reemplázalos para continuar.';
      default:
        return isUpdatingOrder
            ? _resolveUpdateOrderError(error)
            : _resolveCreateOrderError(error);
    }
  }

  bool _isUnavailableProductsProblem(ProblemDetails? problem, int? statusCode) {
    if (statusCode != 409 || problem == null) return false;
    final code = problem.extensions['code']?.toString().trim().toUpperCase();
    if (code == 'CART_PRODUCTS_UNAVAILABLE') return true;
    if (problem.type?.contains('cart-products-unavailable') ?? false) {
      return true;
    }

    final technicalText = '${problem.title ?? ''} ${problem.detail ?? ''}'
        .toLowerCase();
    return technicalText.contains('unavailable items') ||
        technicalText.contains('catalog items not available') ||
        technicalText.contains('catalog items not found') ||
        technicalText.contains('productos no disponibles');
  }

  List<String> _readUnavailableProductIds(ProblemDetails? problem) {
    final rawProducts = problem?.extensions['unavailableProducts'];
    final rawIds = problem?.extensions['unavailableProductIds'];
    final values = rawProducts is List
        ? rawProducts
        : rawIds is List
        ? rawIds
        : const <Object?>[];
    final ids = <String>{};
    for (final value in values) {
      final rawId = value is Map
          ? value['productId'] ?? value['product_id'] ?? value['id']
          : value;
      final productId = rawId?.toString().trim();
      if (productId != null && productId.isNotEmpty) ids.add(productId);
    }
    return List<String>.unmodifiable(ids);
  }

  String _resolveCreateOrderError(DioException error) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (_isUnavailableProductsProblem(problem, statusCode)) {
      return 'Algunos productos de tu carrito ya no están disponibles. Actualiza el carrito y elimínalos o reemplázalos para continuar.';
    }
    final problemMessage = safeProblemMessage(
      problem,
      preferViolation: statusCode == 400,
    );
    if (problemMessage != null) {
      return problemMessage;
    }

    if (statusCode == null) {
      return 'No pudimos conectarnos. Revisa tu conexión e intenta nuevamente.';
    }
    if (statusCode == 400) {
      return 'Revisa los datos de tu pedido antes de continuar.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'Tu sesión no permite crear este pedido. Vuelve a iniciar sesión.';
    }
    if (statusCode == 409) {
      return 'El pedido cambió mientras lo preparábamos. Revisa la información e intenta nuevamente.';
    }
    if (statusCode >= 500) {
      return 'El servicio de pedidos no está disponible por el momento. Intenta más tarde.';
    }
    return 'No pudimos enviar tu pedido. Intenta nuevamente.';
  }

  String _resolveOrderHistoryError(DioException error) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    final problemMessage = safeProblemMessage(
      problem,
      preferViolation: statusCode == 400,
    );
    if (problemMessage != null) {
      return problemMessage;
    }

    if (statusCode == null) {
      return 'No pudimos conectarnos. Revisa tu conexión e intenta nuevamente.';
    }
    if (statusCode == 400) {
      return 'No se pudo consultar los pedidos porque la solicitud no es válida.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'No tienes permisos para ver pedidos.';
    }
    if (statusCode == 404) {
      return 'No se encontró el pedido solicitado.';
    }
    if (statusCode == 429) {
      return 'Realizaste demasiados intentos. Intenta más tarde.';
    }
    if (statusCode >= 500) {
      return 'El servidor de pedidos no responde correctamente.';
    }
    return 'No se pudo consultar el historial de pedidos.';
  }

  String _resolveUpdateOrderError(DioException error) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (_isUnavailableProductsProblem(problem, statusCode)) {
      return 'Algunos productos seleccionados ya no están disponibles. Actualiza el carrito y elimínalos o reemplázalos para continuar.';
    }
    final problemMessage = safeProblemMessage(
      problem,
      preferViolation: statusCode == 400,
    );
    if (problemMessage != null) {
      return problemMessage;
    }

    if (statusCode == null) {
      return 'No se pudo conectar con el servidor de pedidos.';
    }
    if (statusCode == 400) {
      return 'Los ítems seleccionados no son válidos para este pedido.';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'Tu sesión no permite actualizar este pedido. Vuelve a iniciar sesión.';
    }
    if (statusCode == 404) {
      return 'No encontramos el pedido que quieres actualizar.';
    }
    if (statusCode == 409) {
      return 'Ya no es posible agregar productos a este pedido.';
    }
    if (statusCode >= 500) {
      return 'El servicio de pedidos no está disponible por el momento. Intenta más tarde.';
    }
    return 'No pudimos actualizar tu pedido. Intenta nuevamente.';
  }

  Map<String, dynamic>? _extractObject(Object? payload) {
    final map = _asMap(payload);
    if (map == null) return null;

    final dataObject = _asMap(map['data']);
    if (dataObject != null) return dataObject;

    return map;
  }

  List<Object?> _extractItems(Object? payload) {
    final list = _asList(payload);
    if (list != null) return list;

    final map = _asMap(payload);
    if (map == null) return const <Object?>[];

    for (final key in const ['data', 'items', 'results', 'orders']) {
      final items = _asList(map[key]);
      if (items != null) return items;
    }

    return const <Object?>[];
  }

  List<Object?> _readItems(Map<String, dynamic> json) {
    for (final key in const ['items', 'orderItems', 'lines']) {
      final items = _asList(json[key]);
      if (items != null) return items;
    }
    return const <Object?>[];
  }

  List<String> _readOrderItemImageUrls(List<Object?> items) {
    final urls = <String>[];
    final seen = <String>{};

    for (final itemValue in items) {
      final item = _asMap(itemValue);
      if (item == null) continue;

      final imageUrl = _readOrderItemImageUrl(item);
      if (imageUrl == null) continue;

      final trimmedUrl = imageUrl.trim();
      if (trimmedUrl.isEmpty || !seen.add(trimmedUrl)) continue;
      urls.add(trimmedUrl);
    }

    return urls;
  }

  String? _readMerchantImageUrlFromMap(Map<String, dynamic>? json) {
    if (json == null) return null;
    for (final key in const [
      'imageUrl',
      'image_url',
      'logoUrl',
      'logo_url',
      'merchantImageUrl',
      'merchant_image_url',
      'avatarUrl',
      'avatar_url',
      'photoUrl',
      'photo_url',
      'thumbnailUrl',
      'thumbnail_url',
    ]) {
      final value = _readImageUrlValue(json[key]);
      if (value != null) return value;
    }
    return null;
  }

  String? _readImageUrlValue(Object? raw) {
    if (raw == null) return null;

    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;

      final parsed = _asJsonMap(trimmed);
      if (parsed != null) {
        final nestedValue = _readMerchantImageUrlFromMap(parsed);
        if (nestedValue != null) return nestedValue;

        for (final key in const [
          'url',
          'src',
          'href',
          'secure_url',
          'secureUrl',
        ]) {
          final value = _readImageUrlValue(parsed[key]);
          if (value != null) return value;
        }
      }

      return trimmed;
    }

    if (raw is Uri) {
      final value = raw.toString().trim();
      if (value.isNotEmpty) return value;
      return null;
    }

    final map = _asMap(raw);
    if (map != null) {
      final nestedValue = _readMerchantImageUrlFromMap(map);
      if (nestedValue != null) return nestedValue;

      for (final key in const [
        'url',
        'src',
        'href',
        'secure_url',
        'secureUrl',
      ]) {
        final value = _readImageUrlValue(map[key]);
        if (value != null) return value;
      }
      return null;
    }

    if (raw is List) {
      for (final item in raw) {
        final value = _readImageUrlValue(item);
        if (value != null) return value;
      }
    }

    return null;
  }

  String? _readOrderItemImageUrl(Map<String, dynamic> item) {
    final metadata = _asJsonMap(item['metadata']);
    final product = _asMap(item['product']);
    final productMetadata = _asJsonMap(product?['metadata']);

    return (metadata == null
            ? null
            : _readString(metadata, const [
                'imageUrl',
                'image_url',
                'thumbnailUrl',
                'thumbnail_url',
                'photoUrl',
              ])) ??
        _readString(item, const [
          'imageUrl',
          'image_url',
          'productImageUrl',
          'product_image_url',
          'thumbnailUrl',
          'thumbnail_url',
          'photoUrl',
        ]) ??
        (productMetadata == null
            ? null
            : _readString(productMetadata, const [
                'imageUrl',
                'image_url',
                'thumbnailUrl',
                'thumbnail_url',
                'photoUrl',
              ])) ??
        (product == null
            ? null
            : _readString(product, const [
                'imageUrl',
                'image_url',
                'productImageUrl',
                'product_image_url',
                'thumbnailUrl',
                'thumbnail_url',
                'photoUrl',
              ]));
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, dynamic item) => MapEntry(key.toString(), item));
    }
    return null;
  }

  Map<String, dynamic>? _asJsonMap(Object? value) {
    final mapValue = _asMap(value);
    if (mapValue != null) return mapValue;

    if (value is! String) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    try {
      return _asMap(jsonDecode(trimmed));
    } on FormatException {
      return null;
    }
  }

  List<Object?>? _asList(Object? value) {
    if (value is List<Object?>) return value;
    if (value is List) return value.cast<Object?>();
    return null;
  }

  String? _readString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      final value = raw.toString().trim();
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  int? _readInt(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      if (raw is int) return raw;
      if (raw is num) return raw.round();
      if (raw is String) {
        final intValue = int.tryParse(raw.trim());
        if (intValue != null) return intValue;
        final doubleValue = double.tryParse(raw.trim());
        if (doubleValue != null) return doubleValue.round();
      }
    }
    return null;
  }

  double? _readDouble(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      if (raw is double) return raw;
      if (raw is num) return raw.toDouble();
      if (raw is String) {
        final value = double.tryParse(raw.trim());
        if (value != null) return value;
      }
    }
    return null;
  }

  DateTime? _readDateTime(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final raw = json[key];
      if (raw == null) continue;
      final value = raw.toString().trim();
      if (value.isEmpty) continue;
      final parsed = parseApiInstant(value);
      if (parsed != null) return parsed;
    }
    return null;
  }
}
