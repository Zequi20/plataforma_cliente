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

/// What the customer reads as the modality. A service order is PICKUP, but the
/// merchant either sends the professional to the customer's address or
/// receives the customer, and arranges it by phone.
String orderModalityLabel(
  OrderFulfillmentType type, {
  bool isServiceOrder = false,
  bool atCustomerAddress = false,
}) {
  if (!isServiceOrder) return type.label;
  return atCustomerAddress ? 'Servicio a domicilio' : 'Servicio en el local';
}

/// Service orders are PICKUP orders with service lines; older DELIVERY orders
/// with services kept the courier flow.
bool isServiceOrderOf(OrderFulfillmentType type, {required bool hasServices}) {
  return type == OrderFulfillmentType.pickup && hasServices;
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
