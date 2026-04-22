import 'package:flutter/foundation.dart';

enum DeliveryLocationSource {
  gps(apiValue: 'GPS'),
  mapPin(apiValue: 'MAP_PIN'),
  manual(apiValue: 'MANUAL');

  const DeliveryLocationSource({required this.apiValue});

  final String apiValue;
}

DeliveryLocationSource deliveryLocationSourceFromRaw(
  String? raw, {
  DeliveryLocationSource fallback = DeliveryLocationSource.gps,
}) {
  if (raw == null) return fallback;
  final normalized = raw.trim().toUpperCase().replaceAll('-', '_');
  for (final source in DeliveryLocationSource.values) {
    if (source.apiValue == normalized) {
      return source;
    }
  }
  return fallback;
}

@immutable
class DeliveryLocation {
  const DeliveryLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.addressLabel,
    this.capturedAt,
    this.source = DeliveryLocationSource.gps,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final String? addressLabel;
  final DateTime? capturedAt;
  final DeliveryLocationSource source;

  DeliveryLocation copyWith({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    String? addressLabel,
    DateTime? capturedAt,
    DeliveryLocationSource? source,
  }) {
    return DeliveryLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      addressLabel: addressLabel ?? this.addressLabel,
      capturedAt: capturedAt ?? this.capturedAt,
      source: source ?? this.source,
    );
  }
}
