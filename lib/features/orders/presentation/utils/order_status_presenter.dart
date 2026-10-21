import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_status_contract.dart';

enum OrderStatusAudience { customer, merchant, courier }

class OrderStatusPresentation {
  const OrderStatusPresentation({
    required this.label,
    required this.title,
    required this.message,
  });

  final String label;
  final String title;
  final String message;
}

class OrderStatusPresenter {
  const OrderStatusPresenter._();

  static List<String> get timelineStatuses =>
      orderStatusVisualTimeline(fulfillmentType: 'DELIVERY');

  static String normalize(String rawStatus) {
    final normalized = rawStatus.trim().toUpperCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    switch (normalized) {
      case 'PENDING':
        return 'PENDING';
      case 'PLACED':
      case 'ORDER_CREATED':
        return 'CREATED';
      case 'READY':
      case 'AVAILABLE':
      case 'READY_FOR_PICKUP':
      case 'READY_FOR_DELIVERY':
        return 'READY_FOR_PICKUP';
      case 'IN_PROGRESS':
      case 'PROCESSING':
      case 'PREPARING':
      case 'BEING_PREPARED':
        return 'PREPARING';
      case 'SEARCHING_COURIER':
      case 'AWAITING_COURIER':
        return 'CONFIRMED';
      case 'ACCEPTED':
      case 'ORDER_ACCEPTED':
        return 'ASSIGNED';
      case 'INTRANSIT':
      case 'PICKEDUP':
      case 'PICKED_UP':
      case 'ON_THE_WAY':
      case 'OUT_FOR_DELIVERY':
      case 'HEADING_TO_CUSTOMER':
      case 'DISPATCHED':
        return 'IN_TRANSIT';
      case 'COMPLETED':
      case 'DONE':
      case 'FULFILLED':
        return 'DELIVERED';
      case 'CANCELED':
      case 'REJECTED':
      case 'DECLINED':
      case 'VOIDED':
        return 'CANCELLED';
      default:
        final canonical = normalizeCanonicalOrderStatus(normalized);
        switch (canonical) {
          case 'PLACED':
            return 'CREATED';
          case 'PICKED_UP':
            return 'IN_TRANSIT';
          case 'CANCELED':
            return 'CANCELLED';
          default:
            return canonical ?? normalized;
        }
    }
  }

  static bool isKnown(String rawStatus) {
    if (normalizeCanonicalOrderStatus(rawStatus) != null) return true;
    return switch (normalize(rawStatus)) {
      'PENDING' ||
      'CREATED' ||
      'CONFIRMED' ||
      'PREPARING' ||
      'READY_FOR_PICKUP' ||
      'ASSIGNED' ||
      'IN_TRANSIT' ||
      'DELIVERED' ||
      'CANCELLED' => true,
      _ => false,
    };
  }

  /// [isService] marks a service order (see `OrderDetail.isServiceOrder`):
  /// PICKUP underneath, but arranged by the merchant with the customer.
  static OrderStatusPresentation presentation(
    String? rawStatus, {
    OrderFulfillmentType? fulfillmentType = OrderFulfillmentType.delivery,
    OrderStatusAudience audience = OrderStatusAudience.customer,
    bool isService = false,
  }) {
    final normalized = normalize(rawStatus ?? '');
    if (isService && audience == OrderStatusAudience.customer) {
      return _customerServicePresentation(normalized);
    }
    if (isService && audience == OrderStatusAudience.merchant) {
      return _merchantServicePresentation(normalized);
    }
    return switch (audience) {
      OrderStatusAudience.customer => _customerPresentation(
        normalized,
        fulfillmentType,
      ),
      OrderStatusAudience.merchant => _merchantPresentation(
        normalized,
        fulfillmentType,
      ),
      OrderStatusAudience.courier => _courierPresentation(normalized),
    };
  }

  static String label(
    String rawStatus, {
    OrderFulfillmentType fulfillmentType = OrderFulfillmentType.delivery,
    bool isService = false,
  }) {
    final normalizedRaw = rawStatus.trim().toUpperCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    if (orderStatusValues.contains(normalizedRaw)) {
      return orderStatusContractLabel(
        status: normalizedRaw,
        audience: 'customer',
        fulfillmentType: _profile(fulfillmentType, isService: isService),
      );
    }
    return presentation(
      rawStatus,
      fulfillmentType: fulfillmentType,
      isService: isService,
    ).label;
  }

  static List<String> timelineStatusesFor(
    OrderFulfillmentType fulfillmentType, {
    bool isService = false,
  }) {
    return orderStatusVisualTimeline(
      fulfillmentType: _profile(fulfillmentType, isService: isService),
    );
  }

  /// Contract key: SERVICE orders follow the PICKUP workflow with own labels.
  static String _profile(
    OrderFulfillmentType fulfillmentType, {
    required bool isService,
  }) {
    if (isService) return 'SERVICE';
    return fulfillmentType == OrderFulfillmentType.pickup
        ? 'PICKUP'
        : 'DELIVERY';
  }

  static int timelineIndex(
    String rawStatus, {
    OrderFulfillmentType fulfillmentType = OrderFulfillmentType.delivery,
    bool isService = false,
  }) {
    final normalized = normalize(rawStatus);
    if (normalized == 'PENDING') return 0;
    final statuses = timelineStatusesFor(fulfillmentType, isService: isService);
    final index = statuses.indexOf(normalized);
    if (index >= 0) return index;
    if (normalized == 'READY_FOR_PICKUP') {
      return statuses.indexOf('CONFIRMED');
    }
    if (normalized == 'PREPARING') {
      return statuses.indexOf('CONFIRMED');
    }
    if (fulfillmentType == OrderFulfillmentType.pickup &&
        (normalized == 'ASSIGNED' || normalized == 'IN_TRANSIT')) {
      return statuses.indexOf('CONFIRMED');
    }
    return index;
  }

  static bool isFinished(String rawStatus) {
    final normalized = normalize(rawStatus);
    return normalized == 'DELIVERED' || normalized == 'CANCELLED';
  }

  /// The customer can cancel only before the merchant confirms the order.
  static bool canCancel(String rawStatus) {
    return normalizeCanonicalOrderStatus(rawStatus) == 'PLACED';
  }

  static bool canAddItems(String rawStatus) {
    final normalized = normalize(rawStatus);
    return normalized == 'PENDING' ||
        normalized == 'CREATED' ||
        normalized == 'CONFIRMED';
  }

  static bool isSearchingCourier(
    String rawStatus, {
    OrderFulfillmentType fulfillmentType = OrderFulfillmentType.delivery,
  }) {
    return fulfillmentType == OrderFulfillmentType.delivery &&
        normalize(rawStatus) == 'CONFIRMED';
  }

  static bool canTrackCourier(
    String rawStatus, {
    OrderFulfillmentType fulfillmentType = OrderFulfillmentType.delivery,
  }) {
    if (fulfillmentType != OrderFulfillmentType.delivery) return false;
    final normalized = normalize(rawStatus);
    return normalized == 'ASSIGNED' ||
        normalized == 'IN_TRANSIT' ||
        normalized == 'DELIVERED';
  }

  static OrderStatusPresentation _customerPresentation(
    String status,
    OrderFulfillmentType? fulfillmentType,
  ) {
    final isPickup = fulfillmentType == OrderFulfillmentType.pickup;
    switch (status) {
      case 'PENDING':
      case 'CREATED':
        return const OrderStatusPresentation(
          label: 'Recibido',
          title: '¡Recibimos tu pedido!',
          message:
              'El comercio lo revisará en breve. Te avisaremos cuando lo confirme.',
        );
      case 'CONFIRMED':
        return OrderStatusPresentation(
          label: isPickup ? 'En preparación' : 'Buscando repartidor',
          title: '¡Tu pedido fue confirmado!',
          message: isPickup
              ? 'El comercio ya lo está preparando para que puedas retirarlo.'
              : 'Estamos buscando un repartidor disponible. Te avisaremos cuando alguien acepte la entrega.',
        );
      case 'PREPARING':
        return const OrderStatusPresentation(
          label: 'En preparación',
          title: 'Tu pedido está en preparación',
          message: 'El comercio está preparando tu pedido.',
        );
      case 'READY_FOR_PICKUP':
        return OrderStatusPresentation(
          label: 'Listo para retirar',
          title: isPickup
              ? '¡Tu pedido está listo para retirar!'
              : '¡Tu pedido está listo!',
          message: isPickup
              ? 'Ya puedes acercarte al comercio para retirar tu pedido.'
              : 'El comercio terminó de prepararlo y pronto será retirado.',
        );
      case 'ASSIGNED':
        if (isPickup) {
          return const OrderStatusPresentation(
            label: 'En preparación',
            title: 'Tu pedido sigue en preparación',
            message:
                'El comercio continúa preparando tu pedido para que puedas retirarlo.',
          );
        }
        return const OrderStatusPresentation(
          label: 'Repartidor asignado',
          title: '¡Tu pedido ya tiene repartidor!',
          message: 'Un repartidor fue asignado y pronto pasará a retirarlo.',
        );
      case 'IN_TRANSIT':
        if (isPickup) {
          return const OrderStatusPresentation(
            label: 'Listo para retirar',
            title: '¡Tu pedido está listo para retirar!',
            message: 'Ya puedes acercarte al comercio para retirar tu pedido.',
          );
        }
        return const OrderStatusPresentation(
          label: 'En camino',
          title: '¡Tu pedido está en camino!',
          message:
              'El repartidor ya lo retiró y va hacia la dirección de entrega.',
        );
      case 'DELIVERED':
        if (fulfillmentType == null) {
          return const OrderStatusPresentation(
            label: 'Completado',
            title: '¡Pedido completado!',
            message: 'Tu pedido se completó correctamente.',
          );
        }
        return OrderStatusPresentation(
          label: isPickup ? 'Retirado' : 'Entregado',
          title: isPickup ? '¡Pedido retirado!' : '¡Pedido entregado!',
          message: isPickup
              ? 'Tu pedido fue retirado correctamente en el local.'
              : 'Tu pedido llegó a destino. ¡Que lo disfrutes!',
        );
      case 'CANCELLED':
        return const OrderStatusPresentation(
          label: 'Cancelado',
          title: 'Tu pedido fue cancelado',
          message:
              'Este pedido ya no seguirá en curso. Revisa el detalle para más información.',
        );
      default:
        return const OrderStatusPresentation(
          label: 'Con novedades',
          title: 'Hay novedades sobre tu pedido',
          message:
              'Tu pedido recibió una actualización. Revisa el detalle para obtener más información.',
        );
    }
  }

  static OrderStatusPresentation _customerServicePresentation(String status) {
    switch (status) {
      case 'PENDING':
      case 'CREATED':
        return const OrderStatusPresentation(
          label: 'Recibido',
          title: '¡Recibimos tu pedido!',
          message:
              'El comercio lo revisará y te contactará para coordinar el servicio.',
        );
      case 'CONFIRMED':
      case 'PREPARING':
      case 'READY_FOR_PICKUP':
      case 'ASSIGNED':
      case 'IN_TRANSIT':
        return const OrderStatusPresentation(
          label: 'Confirmado',
          title: '¡Tu servicio fue confirmado!',
          message: 'El comercio te contactará para acordar el día y la hora.',
        );
      case 'DELIVERED':
        return const OrderStatusPresentation(
          label: 'Realizado',
          title: '¡Servicio realizado!',
          message: 'El comercio marcó tu servicio como realizado.',
        );
      default:
        return _customerPresentation(status, OrderFulfillmentType.pickup);
    }
  }

  static OrderStatusPresentation _merchantServicePresentation(String status) {
    switch (status) {
      case 'PENDING':
      case 'CREATED':
        return const OrderStatusPresentation(
          label: 'Nuevo',
          title: '¡Tienes un nuevo pedido de servicio!',
          message:
              'Revísalo y llama al cliente para coordinar el día, la hora y el lugar.',
        );
      case 'CONFIRMED':
      case 'PREPARING':
      case 'READY_FOR_PICKUP':
      case 'ASSIGNED':
      case 'IN_TRANSIT':
        return const OrderStatusPresentation(
          label: 'Confirmado',
          title: 'Servicio confirmado',
          message: 'Coordina con el cliente el día y la hora del servicio.',
        );
      case 'DELIVERED':
        return const OrderStatusPresentation(
          label: 'Realizado',
          title: 'Servicio realizado',
          message: 'El servicio quedó registrado como realizado.',
        );
      default:
        return _merchantPresentation(status, OrderFulfillmentType.pickup);
    }
  }

  static OrderStatusPresentation _merchantPresentation(
    String status,
    OrderFulfillmentType? fulfillmentType,
  ) {
    final isPickup = fulfillmentType == OrderFulfillmentType.pickup;
    switch (status) {
      case 'PENDING':
      case 'CREATED':
        return const OrderStatusPresentation(
          label: 'Nuevo',
          title: '¡Tienes un nuevo pedido!',
          message: 'Revísalo y confírmalo para comenzar a prepararlo.',
        );
      case 'CONFIRMED':
        return OrderStatusPresentation(
          label: isPickup ? 'En preparación' : 'Buscando repartidor',
          title: 'Pedido confirmado',
          message: isPickup
              ? 'El pedido ya puede comenzar a prepararse.'
              : 'El pedido está confirmado y la asignación automática busca un repartidor.',
        );
      case 'PREPARING':
        return const OrderStatusPresentation(
          label: 'En preparación',
          title: 'Pedido en preparación',
          message: 'El pedido se está preparando.',
        );
      case 'READY_FOR_PICKUP':
        return OrderStatusPresentation(
          label: 'Listo para retirar',
          title: 'Pedido listo para retirar',
          message: isPickup
              ? 'El cliente ya puede acercarse a retirar su pedido.'
              : 'El repartidor ya puede pasar a retirar el pedido.',
        );
      case 'ASSIGNED':
        if (isPickup) {
          return const OrderStatusPresentation(
            label: 'En preparación',
            title: 'Pedido en preparación',
            message:
                'Continúa preparando el pedido para el retiro del cliente.',
          );
        }
        return const OrderStatusPresentation(
          label: 'Repartidor asignado',
          title: 'Repartidor asignado',
          message:
              'Un repartidor pasará a retirar el pedido cuando esté listo.',
        );
      case 'IN_TRANSIT':
        return OrderStatusPresentation(
          label: isPickup ? 'Retirado' : 'En camino',
          title: isPickup
              ? 'Pedido retirado'
              : 'Pedido retirado por el repartidor',
          message: isPickup
              ? 'El cliente retiró el pedido en el local.'
              : 'El repartidor ya retiró el pedido y va hacia el cliente.',
        );
      case 'DELIVERED':
        if (fulfillmentType == null) {
          return const OrderStatusPresentation(
            label: 'Completado',
            title: 'Pedido completado',
            message: 'El pedido se completó correctamente.',
          );
        }
        return OrderStatusPresentation(
          label: isPickup ? 'Retirado' : 'Entregado',
          title: isPickup ? 'Pedido retirado' : 'Pedido entregado',
          message: isPickup
              ? 'El cliente retiró el pedido correctamente.'
              : 'El pedido fue entregado correctamente al cliente.',
        );
      case 'CANCELLED':
        return const OrderStatusPresentation(
          label: 'Cancelado',
          title: 'Pedido cancelado',
          message: 'Este pedido ya no seguirá en curso.',
        );
      default:
        return const OrderStatusPresentation(
          label: 'Con novedades',
          title: 'Hay novedades sobre un pedido',
          message:
              'Un pedido recibió una actualización. Revisa el detalle para obtener más información.',
        );
    }
  }

  static OrderStatusPresentation _courierPresentation(String status) {
    switch (status) {
      case 'PENDING':
      case 'CREATED':
      case 'CONFIRMED':
      case 'READY_FOR_PICKUP':
        return const OrderStatusPresentation(
          label: 'Listo para retirar',
          title: 'Pedido listo para retirar',
          message:
              'El pedido está listo en el comercio. Revisa los detalles antes de comenzar.',
        );
      case 'PREPARING':
        return const OrderStatusPresentation(
          label: 'En preparación',
          title: 'Pedido en preparación',
          message: 'El comercio todavía está preparando el pedido.',
        );
      case 'ASSIGNED':
        return const OrderStatusPresentation(
          label: 'Asignado',
          title: 'Nueva entrega asignada',
          message:
              'Tienes una nueva entrega. Revisa los detalles para comenzar.',
        );
      case 'IN_TRANSIT':
        return const OrderStatusPresentation(
          label: 'En camino',
          title: 'Entrega en curso',
          message:
              'El pedido ya fue retirado. Continúa hacia la dirección de entrega.',
        );
      case 'DELIVERED':
        return const OrderStatusPresentation(
          label: 'Entregado',
          title: 'Entrega completada',
          message: 'El pedido fue entregado correctamente.',
        );
      case 'CANCELLED':
        return const OrderStatusPresentation(
          label: 'Cancelado',
          title: 'Entrega cancelada',
          message:
              'Este pedido ya no debe entregarse. Revisa el detalle para más información.',
        );
      default:
        return const OrderStatusPresentation(
          label: 'Con novedades',
          title: 'Hay novedades sobre una entrega',
          message:
              'Una entrega recibió una actualización. Revisa los detalles para obtener más información.',
        );
    }
  }
}
