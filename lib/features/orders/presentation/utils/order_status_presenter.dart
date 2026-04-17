import '../../domain/entities/order_fulfillment_type.dart';

class OrderStatusPresenter {
  const OrderStatusPresenter._();

  static const List<String> timelineStatuses = <String>[
    'CREATED',
    'CONFIRMED',
    'ASSIGNED',
    'IN_TRANSIT',
    'DELIVERED',
  ];
  static const List<String> _pickupTimelineStatuses = <String>[
    'CREATED',
    'CONFIRMED',
    'DELIVERED',
  ];

  static String normalize(String rawStatus) {
    final normalized = rawStatus
        .trim()
        .toUpperCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    if (normalized == 'PLACED') return 'CREATED';
    if (normalized == 'INTRANSIT') return 'IN_TRANSIT';
    if (normalized == 'CANCELED') return 'CANCELLED';
    if (normalized == 'PICKEDUP' || normalized == 'PICKED_UP') {
      return 'IN_TRANSIT';
    }
    return normalized;
  }

  static String label(String rawStatus) {
    switch (normalize(rawStatus)) {
      case 'PENDING':
        return 'Pendiente';
      case 'CREATED':
        return 'Creado';
      case 'CONFIRMED':
        return 'Confirmado';
      case 'ASSIGNED':
        return 'Asignado';
      case 'IN_TRANSIT':
        return 'En camino';
      case 'DELIVERED':
        return 'Entregado';
      case 'CANCELLED':
        return 'Cancelado';
      default:
        return rawStatus;
    }
  }

  static List<String> timelineStatusesFor(
    OrderFulfillmentType fulfillmentType,
  ) {
    if (fulfillmentType == OrderFulfillmentType.pickup) {
      return _pickupTimelineStatuses;
    }
    return timelineStatuses;
  }

  static int timelineIndex(
    String rawStatus, {
    OrderFulfillmentType fulfillmentType = OrderFulfillmentType.delivery,
  }) {
    final normalized = normalize(rawStatus);
    if (normalized == 'PENDING') return 0;
    final statuses = timelineStatusesFor(fulfillmentType);
    final index = statuses.indexOf(normalized);
    if (index >= 0) return index;
    if (fulfillmentType == OrderFulfillmentType.pickup &&
        normalized == 'IN_TRANSIT') {
      return statuses.indexOf('CONFIRMED');
    }
    return index;
  }

  static bool isFinished(String rawStatus) {
    final normalized = normalize(rawStatus);
    return normalized == 'DELIVERED' || normalized == 'CANCELLED';
  }

  static bool canAddItems(String rawStatus) {
    final normalized = normalize(rawStatus);
    return normalized == 'PENDING' ||
        normalized == 'CREATED' ||
        normalized == 'CONFIRMED';
  }
}
