import '../../../core/utils/currency_formatter.dart';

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

  switch (normalizedSource) {
    case 'order.created.customer':
      return _customerOrderCreatedCopy(data, fallbackBody);
    case 'order.price_confirmed.customer':
      return _customerPriceConfirmedCopy(data);
    case 'order.assigned.customer':
      return const NotificationCopy(
        title: '¡Tu pedido ya tiene repartidor!',
        body:
            'Ya asignamos un repartidor. Te avisaremos cuando retire tu pedido.',
      );
    case 'order.created.merchant':
      return const NotificationCopy(
        title: '¡Tienes un nuevo pedido!',
        body: 'Revísalo y confírmalo para comenzar a prepararlo.',
      );
    case 'order.assigned.merchant':
      return const NotificationCopy(
        title: 'Repartidor asignado',
        body: 'Un repartidor pasará a retirar el pedido cuando esté listo.',
      );
    case 'order.assigned.courier':
      return const NotificationCopy(
        title: 'Nuevo pedido asignado',
        body:
            'Tienes una nueva entrega. Revisa los detalles y confirma el retiro cuando estés listo.',
      );
    case 'order.status_changed':
    case 'orders.order.status_changed':
    case 'order_status_changed':
      return _orderStatusCopy(
        _readText(data['status']) ?? _readText(data['toStatus']),
        fallbackTitle: fallbackTitle,
        fallbackBody: fallbackBody,
      );
    default:
      return NotificationCopy(title: fallbackTitle, body: fallbackBody);
  }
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
  required String fallbackTitle,
  required String fallbackBody,
}) {
  final status = rawStatus?.trim().toUpperCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );

  switch (status) {
    case 'PENDING':
    case 'PLACED':
    case 'CREATED':
      return const NotificationCopy(
        title: '¡Recibimos tu pedido!',
        body:
            'El comercio lo revisará en breve. Te avisaremos cuando lo confirme.',
      );
    case 'CONFIRMED':
      return const NotificationCopy(
        title: '¡Tu pedido fue confirmado!',
        body: 'El comercio ya está preparando tu pedido.',
      );
    case 'ASSIGNED':
      return const NotificationCopy(
        title: '¡Tu pedido ya tiene repartidor!',
        body: 'Un repartidor fue asignado y pronto pasará a retirarlo.',
      );
    case 'PICKEDUP':
    case 'PICKED_UP':
    case 'IN_TRANSIT':
      return const NotificationCopy(
        title: '¡Tu pedido está en camino!',
        body: 'El repartidor ya lo retiró y va hacia la dirección de entrega.',
      );
    case 'DELIVERED':
    case 'COMPLETED':
      return const NotificationCopy(
        title: '¡Pedido entregado!',
        body: 'Tu pedido llegó a destino. ¡Que lo disfrutes!',
      );
    case 'CANCELED':
    case 'CANCELLED':
      return const NotificationCopy(
        title: 'Tu pedido fue cancelado',
        body:
            'Este pedido ya no seguirá en curso. Revisa el detalle para más información.',
      );
    default:
      return NotificationCopy(title: fallbackTitle, body: fallbackBody);
  }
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
