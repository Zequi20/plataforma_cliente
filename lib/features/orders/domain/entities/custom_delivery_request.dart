import 'package:flutter/foundation.dart';

@immutable
class CustomDeliveryLocation {
  const CustomDeliveryLocation({
    required this.latitude,
    required this.longitude,
    this.label,
    this.address,
  });

  final double latitude;
  final double longitude;
  final String? label;
  final String? address;

  Map<String, Object?> toJson({bool includeLabel = false}) {
    return <String, Object?>{
      if (includeLabel && label != null) 'label': label,
      if (address != null && address!.trim().isNotEmpty) 'address': address,
      'latitude': latitude,
      'longitude': longitude,
    };
  }
}

@immutable
class CustomDeliveryRequest {
  const CustomDeliveryRequest({
    required this.origin,
    required this.productDescription,
    required this.destination,
    required this.contactPhone,
  });

  final CustomDeliveryLocation origin;
  final String productDescription;
  final CustomDeliveryLocation destination;
  final String contactPhone;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'origin': origin.toJson(includeLabel: true),
      'productDescription': productDescription,
      'destination': destination.toJson(),
      'contactPhone': contactPhone,
    };
  }
}
