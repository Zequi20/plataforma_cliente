import '../domain/entities/delivery_location.dart';
import '../domain/entities/order_drafts.dart';
import '../domain/entities/order_fulfillment_type.dart';
import '../domain/repositories/orders_repository.dart';

/// Request bodies for order creation. Built once per attempt and stored as
/// they are, so a retry sends byte-for-byte the same JSON (the API hashes the
/// serialized body). Keep the key order stable when editing these builders.
Map<String, Object?> buildCatalogOrderPayload(CatalogOrderDraft draft) {
  final quote = draft.quote;
  final requiresAddress =
      draft.fulfillmentType.requiresAddress || draft.serviceAtCustomerAddress;
  final location = requiresAddress ? draft.deliveryLocation : null;
  if (location != null &&
      (!_isValidCoordinate(location.latitude, min: -90, max: 90) ||
          !_isValidCoordinate(location.longitude, min: -180, max: 180))) {
    throw const OrderCreationException(
      'La ubicación seleccionada no es válida para el pedido.',
      failure: OrderCreationFailure.validation,
    );
  }
  final address = requiresAddress ? _resolveAddress(draft, location) : null;

  return <String, Object?>{
    'merchantId': _intOrString(draft.merchantId),
    'fulfillmentType': draft.fulfillmentType.apiValue,
    'currency': quote.currency,
    'items': <Map<String, Object?>>[
      for (final line in quote.lines)
        <String, Object?>{
          'productId': _intOrString(line.productId),
          'quantity': line.quantity,
          'unitPrice': line.unitPrice,
        },
    ],
    'acceptedAmounts': <String, Object?>{
      'subtotal': quote.subtotal,
      'deliveryFee': quote.deliveryFee,
      'total': quote.total,
      'currency': quote.currency,
    },
    'address': ?address,
    if (location != null)
      'deliveryLocation': <String, Object?>{
        'latitude': location.latitude,
        'longitude': location.longitude,
      },
    'addressReference': ?(requiresAddress
        ? _text(draft.addressReference)
        : null),
    'contactPhone': ?_text(draft.contactPhone),
    ...?draft.payment?.toPayload(),
    'notes': ?_text(draft.notes),
  };
}

Map<String, Object?> buildCustomOrderPayload(CustomOrderDraft draft) {
  final currency = draft.currency.trim().toUpperCase();
  return <String, Object?>{
    ...draft.request.toJson(),
    'currency': currency.isEmpty ? 'PYG' : currency,
    ...?draft.payment?.toPayload(),
    'notes': ?_text(draft.notes),
  };
}

String _resolveAddress(CatalogOrderDraft draft, DeliveryLocation? location) {
  final typed = draft.address?.trim() ?? '';
  if (typed.isNotEmpty) {
    if (typed.length < 6 && location == null) {
      throw const OrderCreationException(
        'La dirección es demasiado corta.',
        failure: OrderCreationFailure.validation,
      );
    }
    return typed;
  }
  if (location != null) {
    final label = location.addressLabel?.trim();
    if (label != null && label.isNotEmpty) return label;
    return 'GPS ${location.latitude.toStringAsFixed(6)}, '
        '${location.longitude.toStringAsFixed(6)}';
  }
  throw const OrderCreationException(
    'Ingresa la dirección de entrega o usa tu ubicación actual.',
    failure: OrderCreationFailure.validation,
  );
}

String? _text(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

Object _intOrString(String value) {
  final trimmed = value.trim();
  return int.tryParse(trimmed) ?? trimmed;
}

bool _isValidCoordinate(
  double value, {
  required double min,
  required double max,
}) => value.isFinite && value >= min && value <= max;
