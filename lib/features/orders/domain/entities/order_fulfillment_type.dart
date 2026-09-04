enum OrderFulfillmentType { delivery, pickup }

extension OrderFulfillmentTypeX on OrderFulfillmentType {
  String get apiValue {
    switch (this) {
      case OrderFulfillmentType.delivery:
        return 'DELIVERY';
      case OrderFulfillmentType.pickup:
        return 'PICKUP';
    }
  }

  String get label {
    switch (this) {
      case OrderFulfillmentType.delivery:
        return 'Entrega a domicilio';
      case OrderFulfillmentType.pickup:
        return 'Retiro en local';
    }
  }

  bool get requiresAddress => this == OrderFulfillmentType.delivery;
}

OrderFulfillmentType orderFulfillmentTypeFromRaw(String? raw) {
  final normalized = raw?.trim().toUpperCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  if (normalized == null || normalized.isEmpty) {
    return OrderFulfillmentType.delivery;
  }

  if (normalized == 'PICKUP' || normalized == 'PICK_UP') {
    return OrderFulfillmentType.pickup;
  }
  return OrderFulfillmentType.delivery;
}
