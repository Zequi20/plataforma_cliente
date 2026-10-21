import '../../../core/utils/currency_formatter.dart';
import '../../orders/domain/entities/order_fulfillment_type.dart';
import '../../orders/presentation/utils/order_status_presenter.dart';

class NotificationCopy {
  const NotificationCopy({required this.title, required this.body});

  final String title;
  final String body;
}

NotificationCopy resolveFriendlyNotificationCopy({
  required String? source,
  required Map<String, dynamic> data,
  required String fallbackTitle,
  required String fallbackBody,
}) {
  final normalizedSource = source?.trim().toLowerCase() ?? '';
  final audience = _audienceFromSource(normalizedSource);
  final fulfillmentType = _fulfillmentTypeFromData(data);
  // notify-svc marks PICKUP orders with service lines (see isServiceOrder).
  final isService = _readText(data['serviceOrder'])?.toLowerCase() == 'true';

  switch (normalizedSource) {
    case 'order.operational_message.customer':
    case 'orders.order.operational_message_created':
      return NotificationCopy(
        title: 'Mensaje del repartidor',
        body: fallbackBody.isEmpty
            ? 'El repartidor te envió una actualización sobre tu pedido.'
            : fallbackBody,
      );
    case 'order.created.customer' when !isService:
      return _customerOrderCreatedCopy(data, fallbackBody);
    case 'order.price_confirmed.customer':
      return _customerPriceConfirmedCopy(data);
    case 'order.estimated_delivery_updated.customer':
      return const NotificationCopy(
        title: 'Cambió la hora estimada',
        body:
            'La hora estimada de tu pedido fue actualizada. Toca para ver los detalles.',
      );
    case 'order.assigned.customer':
      return _orderStatusCopy(
        'ASSIGNED',
        audience: OrderStatusAudience.customer,
        fulfillmentType: fulfillmentType,
        isService: isService,
      );
    case 'order.created.merchant':
      return _orderStatusCopy(
        'CREATED',
        audience: OrderStatusAudience.merchant,
        fulfillmentType: fulfillmentType,
        isService: isService,
      );
    case 'order.assigned.merchant':
      return _orderStatusCopy(
        'ASSIGNED',
        audience: OrderStatusAudience.merchant,
        fulfillmentType: fulfillmentType,
        isService: isService,
      );
    case 'order.assigned.courier':
      return _orderStatusCopy(
        'ASSIGNED',
        audience: OrderStatusAudience.courier,
        fulfillmentType: fulfillmentType,
        isService: isService,
      );
  }

  final rawStatus =
      _readStatus(data) ?? _inferStatusFromSource(normalizedSource);
  if (rawStatus != null) {
    return _orderStatusCopy(
      rawStatus,
      audience: audience,
      fulfillmentType: fulfillmentType,
      isService: isService,
    );
  }

  return _safeFallbackCopy(fallbackTitle, fallbackBody, audience: audience);
}

NotificationCopy _customerOrderCreatedCopy(
  Map<String, dynamic> data,
  String fallbackBody,
) {
  final orderType =
      _readText(data['orderType']) ?? _readText(data['order_type']);
  final isCustom =
      orderType?.toUpperCase() == 'CUSTOM' ||
      fallbackBody.toLowerCase().contains('pedido libre');

  return NotificationCopy(
    title: '¡Recibimos tu pedido!',
    body: isCustom
        ? 'Tu pedido libre quedó registrado. Te avisaremos cuando confirmen el precio final.'
        : 'El comercio lo revisará enseguida. Te avisaremos cuando lo confirme.',
  );
}

NotificationCopy _customerPriceConfirmedCopy(Map<String, dynamic> data) {
  final total = _formatTotal(data);

  return NotificationCopy(
    title: '¡El precio está confirmado!',
    body: total == null
        ? 'Ya puedes revisar el precio final en el detalle de tu pedido.'
        : 'El total de tu pedido es $total. Ya puedes verlo en el detalle.',
  );
}

NotificationCopy _orderStatusCopy(
  String? rawStatus, {
  required OrderStatusAudience audience,
  required OrderFulfillmentType? fulfillmentType,
  bool isService = false,
}) {
  final presentation = OrderStatusPresenter.presentation(
    rawStatus,
    audience: audience,
    fulfillmentType: fulfillmentType,
    isService: isService,
  );
  return NotificationCopy(
    title: presentation.title,
    body: presentation.message,
  );
}

NotificationCopy _safeFallbackCopy(
  String fallbackTitle,
  String fallbackBody, {
  required OrderStatusAudience audience,
}) {
  final title = fallbackTitle.trim();
  final body = fallbackBody.trim();
  if (title.isNotEmpty &&
      !_containsTechnicalText(title) &&
      !_containsTechnicalText(body)) {
    return NotificationCopy(
      title: title,
      body: body.isEmpty ? _genericPresentation(audience).message : body,
    );
  }

  final generic = _genericPresentation(audience);
  return NotificationCopy(title: generic.title, body: generic.message);
}

OrderStatusPresentation _genericPresentation(OrderStatusAudience audience) {
  return OrderStatusPresenter.presentation('', audience: audience);
}

OrderStatusAudience _audienceFromSource(String source) {
  if (source.endsWith('.merchant') || source.contains('merchant')) {
    return OrderStatusAudience.merchant;
  }
  if (source.endsWith('.courier') || source.contains('courier')) {
    return OrderStatusAudience.courier;
  }
  return OrderStatusAudience.customer;
}

OrderFulfillmentType? _fulfillmentTypeFromData(Map<String, dynamic> data) {
  final raw =
      _readText(data['fulfillmentType']) ??
      _readText(data['fulfillment_type']) ??
      _readText(data['deliveryType']) ??
      _readText(data['delivery_type']) ??
      _readText(data['fulfillment']);
  final normalized = raw?.trim().toUpperCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  if (normalized != 'DELIVERY' &&
      normalized != 'PICKUP' &&
      normalized != 'PICK_UP') {
    return null;
  }
  return orderFulfillmentTypeFromRaw(normalized);
}

String? _readStatus(Map<String, dynamic> data) {
  return _readText(data['status']) ??
      _readText(data['toStatus']) ??
      _readText(data['to_status']) ??
      _readText(data['orderStatus']) ??
      _readText(data['order_status']);
}

String? _inferStatusFromSource(String source) {
  if (source.contains('in_progress') ||
      source.contains('processing') ||
      source.contains('preparing')) {
    return 'PREPARING';
  }
  if (source.contains('ready_for_pickup') || source.endsWith('.ready')) {
    return 'READY_FOR_PICKUP';
  }
  if (source.contains('picked_up') ||
      source.contains('in_transit') ||
      source.contains('out_for_delivery')) {
    return 'IN_TRANSIT';
  }
  if (source.contains('delivered') || source.contains('completed')) {
    return 'DELIVERED';
  }
  if (source.contains('cancel') || source.contains('rejected')) {
    return 'CANCELLED';
  }
  if (source.contains('assigned') || source.contains('accepted')) {
    return 'ASSIGNED';
  }
  if (source.contains('confirmed')) return 'CONFIRMED';
  if (source.contains('created') || source.contains('placed')) {
    return 'CREATED';
  }
  return null;
}

bool _containsTechnicalText(String text) {
  final normalized = text.trim();
  if (normalized.isEmpty) return false;
  if (RegExp(
    r'\b(status|state|enum|payload|id|pickup|checkout|delivery|merchant|courier|customer)\b',
    caseSensitive: false,
  ).hasMatch(normalized)) {
    return true;
  }
  if (RegExp(r'\b[A-Za-z0-9]+(?:_[A-Za-z0-9]+)+\b').hasMatch(normalized)) {
    return true;
  }
  if (RegExp(
    r'\b(PENDING|PLACED|CREATED|CONFIRMED|IN_PROGRESS|PROCESSING|PREPARING|READY|READY_FOR_PICKUP|AVAILABLE|ASSIGNED|ACCEPTED|PICKEDUP|PICKED_UP|ON_THE_WAY|IN_TRANSIT|DELIVERED|COMPLETED|CANCELED|CANCELLED|REJECTED|PICK_UP|PICKUP|DELIVERY)\b',
    caseSensitive: false,
  ).hasMatch(normalized)) {
    return true;
  }
  return RegExp(r'\b[A-Z][A-Z0-9]{2,}\b').hasMatch(normalized);
}

String? _formatTotal(Map<String, dynamic> data) {
  final rawTotal = _readText(data['total']);
  if (rawTotal == null) return null;

  final currency = _readText(data['currency']);
  if (currency?.toUpperCase() == 'PYG') {
    final amount = num.tryParse(rawTotal);
    if (amount != null) return CurrencyFormatter.formatGuarani(amount);
  }

  return currency == null ? rawTotal : '$rawTotal ${currency.toUpperCase()}';
}

String? _readText(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}
