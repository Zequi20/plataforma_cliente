import 'package:flutter/foundation.dart';

import 'order_fulfillment_type.dart';

/// Reads an API amount ("30000", "19.95" or a number) without rounding.
/// Returns null for absent or unreadable values: an unknown amount is never 0.
num? parseApiAmount(Object? raw) {
  if (raw is num) return raw;
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return num.tryParse(trimmed);
  }
  return null;
}

bool sameAmount(num? a, num? b) {
  if (a == null || b == null) return a == b;
  return (a - b).abs() < 0.0001;
}

/// One line of the authoritative catalog quote (`POST /orders/quote`).
@immutable
class CatalogQuoteLine {
  const CatalogQuoteLine({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String productId;
  final String name;
  final int quantity;
  final num unitPrice;
  final num lineTotal;
}

/// Amounts the server will charge for a catalog order. The app shows them as
/// they are and sends them back as `acceptedAmounts`; it never prices items.
@immutable
class CatalogQuote {
  const CatalogQuote({
    required this.merchantId,
    required this.fulfillmentType,
    required this.currency,
    required this.lines,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
    this.reservesStock = false,
  });

  final String merchantId;
  final OrderFulfillmentType fulfillmentType;
  final String currency;
  final List<CatalogQuoteLine> lines;
  final num subtotal;
  final num deliveryFee;
  final num total;

  /// The API reports `stockReservation: "NONE"`: availability is a catalog
  /// status, nothing is held for the customer (F05).
  final bool reservesStock;

  CatalogQuoteLine? lineFor(String productId) {
    for (final line in lines) {
      if (line.productId == productId) return line;
    }
    return null;
  }

  /// True when accepting [other] means accepting exactly the same amounts.
  bool hasSameAmountsAs(CatalogQuote other) {
    if (currency != other.currency ||
        fulfillmentType != other.fulfillmentType ||
        !sameAmount(subtotal, other.subtotal) ||
        !sameAmount(deliveryFee, other.deliveryFee) ||
        !sameAmount(total, other.total) ||
        lines.length != other.lines.length) {
      return false;
    }
    for (final line in lines) {
      final otherLine = other.lineFor(line.productId);
      if (otherLine == null ||
          otherLine.quantity != line.quantity ||
          !sameAmount(otherLine.unitPrice, line.unitPrice)) {
        return false;
      }
    }
    return true;
  }
}

/// `POST /orders/custom/quote`: an estimate of the delivery leg only. The
/// purchase cost and the final price are confirmed after creation.
@immutable
class CustomDeliveryQuote {
  const CustomDeliveryQuote({
    required this.estimatedDeliveryCost,
    required this.currency,
    this.distanceKm,
  });

  final num estimatedDeliveryCost;
  final String currency;
  final num? distanceKm;
}

/// Result of adding items, before the customer accepts it (H07).
@immutable
class ItemsAdditionPreview {
  const ItemsAdditionPreview({
    required this.currency,
    required this.previousTotal,
    required this.addedSubtotal,
    required this.newTotal,
    this.version,
  });

  final String currency;
  final num? previousTotal;
  final num addedSubtotal;
  final num newTotal;
  final int? version;
}

enum OrderPaymentMethod {
  cash(apiValue: 'CASH', label: 'Efectivo'),
  transfer(apiValue: 'TRANSFER', label: 'Transferencia');

  const OrderPaymentMethod({required this.apiValue, required this.label});

  final String apiValue;
  final String label;
}

OrderPaymentMethod? orderPaymentMethodFromRaw(Object? raw) {
  final normalized = raw?.toString().trim().toUpperCase();
  for (final method in OrderPaymentMethod.values) {
    if (method.apiValue == normalized) return method;
  }
  return null;
}

/// Derived by the API from method, declared cash and total. None of these
/// values means money was received.
enum OrderPaymentStatus {
  notSpecified('NOT_SPECIFIED'),
  transferSelected('TRANSFER_SELECTED'),
  cashAmountNotDeclared('CASH_AMOUNT_NOT_DECLARED'),
  cashAwaitingTotal('CASH_AWAITING_TOTAL'),
  cashCovered('CASH_COVERED'),
  cashAmountPending('CASH_AMOUNT_PENDING'),

  /// Value this app version does not know; shown without inventing a state.
  unknown('UNKNOWN');

  const OrderPaymentStatus(this.apiValue);

  final String apiValue;

  bool get requiresCustomerAction =>
      this == OrderPaymentStatus.cashAmountPending;
}

OrderPaymentStatus? orderPaymentStatusFromRaw(Object? raw) {
  if (raw == null) return null;
  final normalized = raw.toString().trim().toUpperCase();
  if (normalized.isEmpty) return null;
  for (final status in OrderPaymentStatus.values) {
    if (status.apiValue == normalized) return status;
  }
  return OrderPaymentStatus.unknown;
}

/// Payment chosen in checkout. [cashAmount] is what the customer will hand
/// over; null means "no change needed / not declared".
@immutable
class OrderPaymentSelection {
  const OrderPaymentSelection({required this.method, this.cashAmount});

  final OrderPaymentMethod method;
  final num? cashAmount;

  Map<String, Object?> toPayload() => <String, Object?>{
    'paymentMethod': method.apiValue,
    if (method == OrderPaymentMethod.cash && cashAmount != null)
      'cashAmount': cashAmount,
  };
}
