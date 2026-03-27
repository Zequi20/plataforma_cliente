class OrderStatusPresenter {
  const OrderStatusPresenter._();

  static const List<String> timelineStatuses = <String>[
    'CREATED',
    'CONFIRMED',
    'ASSIGNED',
    'IN_TRANSIT',
    'DELIVERED',
  ];

  static String normalize(String rawStatus) {
    final normalized = rawStatus.trim().toUpperCase();
    if (normalized == 'INTRANSIT') return 'IN_TRANSIT';
    if (normalized == 'CANCELED') return 'CANCELLED';
    return normalized;
  }

  static String label(String rawStatus) {
    switch (normalize(rawStatus)) {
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

  static int timelineIndex(String rawStatus) {
    final normalized = normalize(rawStatus);
    final index = timelineStatuses.indexOf(normalized);
    return index;
  }

  static bool isFinished(String rawStatus) {
    final normalized = normalize(rawStatus);
    return normalized == 'DELIVERED' || normalized == 'CANCELLED';
  }
}
