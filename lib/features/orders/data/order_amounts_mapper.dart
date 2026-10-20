import '../domain/entities/order_amounts.dart';
import '../domain/entities/order_fulfillment_type.dart';

/// Reads `POST /orders/quote` (and the `quote` of a 409 ORDER_AMOUNTS_CHANGED).
/// Returns null unless every amount is present: a partial quote is not
/// something the customer can accept.
CatalogQuote? catalogQuoteFromJson(Map<String, dynamic>? json) {
  if (json == null) return null;
  final subtotal = parseApiAmount(json['subtotal']);
  final deliveryFee = parseApiAmount(json['deliveryFee']);
  final total = parseApiAmount(json['total']);
  final currency = json['currency']?.toString().trim().toUpperCase();
  final rawLines = json['lines'];
  if (subtotal == null ||
      deliveryFee == null ||
      total == null ||
      currency == null ||
      currency.isEmpty ||
      rawLines is! List) {
    return null;
  }

  final lines = <CatalogQuoteLine>[];
  for (final raw in rawLines) {
    if (raw is! Map) return null;
    final productId = raw['productId']?.toString().trim();
    final quantity = parseApiAmount(raw['quantity']);
    final unitPrice = parseApiAmount(raw['unitPrice']);
    final lineTotal = parseApiAmount(raw['lineTotal']);
    if (productId == null ||
        productId.isEmpty ||
        quantity == null ||
        unitPrice == null ||
        lineTotal == null) {
      return null;
    }
    lines.add(
      CatalogQuoteLine(
        productId: productId,
        name: raw['name']?.toString() ?? productId,
        quantity: quantity.toInt(),
        unitPrice: unitPrice,
        lineTotal: lineTotal,
      ),
    );
  }

  return CatalogQuote(
    merchantId: json['merchantId']?.toString() ?? '',
    fulfillmentType: orderFulfillmentTypeFromRaw(
      json['fulfillmentType']?.toString(),
    ),
    currency: currency,
    lines: List<CatalogQuoteLine>.unmodifiable(lines),
    subtotal: subtotal,
    deliveryFee: deliveryFee,
    total: total,
    reservesStock:
        json['stockReservation']?.toString().toUpperCase() != 'NONE' &&
        json['stockReservation'] != null,
  );
}

/// Reads the `preview` of an items addition conflict.
ItemsAdditionPreview? itemsAdditionPreviewFromJson(Map<String, dynamic>? json) {
  if (json == null) return null;
  final total = parseApiAmount(json['total']);
  final subtotal = parseApiAmount(json['subtotal']);
  final deliveryFee = parseApiAmount(json['deliveryFee']);
  if (total == null) return null;
  final addedLines = json['addedLines'];
  num added = 0;
  if (addedLines is List) {
    for (final line in addedLines) {
      if (line is! Map) continue;
      final unitPrice = parseApiAmount(line['unitPrice']);
      final quantity = parseApiAmount(line['quantity']);
      if (unitPrice != null && quantity != null) added += unitPrice * quantity;
    }
  }
  final version = json['version'];
  return ItemsAdditionPreview(
    currency: json['currency']?.toString().toUpperCase() ?? 'PYG',
    previousTotal: subtotal == null || deliveryFee == null
        ? null
        : subtotal + deliveryFee - added,
    addedSubtotal: added,
    newTotal: total,
    version: version is int ? version : int.tryParse('$version'),
  );
}
