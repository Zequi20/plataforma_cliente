import 'package:flutter/foundation.dart';

import 'custom_delivery_request.dart';
import 'delivery_location.dart';
import 'order_amounts.dart';
import 'order_fulfillment_type.dart';

/// Everything the customer accepted for a catalog order. Amounts come from
/// [quote]; the payload carries them as `acceptedAmounts` and per-item
/// `unitPrice` so the API rejects any change instead of charging it.
@immutable
class CatalogOrderDraft {
  const CatalogOrderDraft({
    required this.merchantId,
    required this.quote,
    this.address,
    this.deliveryLocation,
    this.addressReference,
    this.contactPhone,
    this.payment,
    this.notes,
    this.serviceAtCustomerAddress = false,
  });

  final String merchantId;
  final CatalogQuote quote;
  final String? address;
  final DeliveryLocation? deliveryLocation;
  final String? addressReference;
  final String? contactPhone;
  final OrderPaymentSelection? payment;
  final String? notes;

  /// A service the professional performs at [address]: the order is PICKUP
  /// but still carries the address for the visit.
  final bool serviceAtCustomerAddress;

  OrderFulfillmentType get fulfillmentType => quote.fulfillmentType;
}

@immutable
class CustomOrderDraft {
  const CustomOrderDraft({
    required this.request,
    this.payment,
    this.notes,
    this.currency = 'PYG',
  });

  final CustomDeliveryRequest request;
  final OrderPaymentSelection? payment;
  final String? notes;
  final String currency;
}
