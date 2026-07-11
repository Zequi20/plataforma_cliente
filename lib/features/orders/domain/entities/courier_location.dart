import 'package:flutter/foundation.dart';

@immutable
class CourierLocation {
  const CourierLocation({
    required this.orderId,
    required this.courierId,
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    required this.receivedAt,
    this.accuracyMeters,
    this.heading,
    this.speedMetersPerSecond,
  });

  final String orderId;
  final String courierId;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final double? heading;
  final double? speedMetersPerSecond;
  final DateTime capturedAt;
  final DateTime receivedAt;
}

CourierLocation? courierLocationFromJson(Object? value) {
  final json = _asMap(value);
  if (json == null) return null;

  final orderId = _readString(json['orderId']);
  final courierId = _readString(json['courierId']);
  final latitude = _readDouble(json['latitude']);
  final longitude = _readDouble(json['longitude']);
  final capturedAt = _readDateTime(json['capturedAt']);
  final receivedAt = _readDateTime(json['receivedAt']);

  if (orderId == null ||
      courierId == null ||
      latitude == null ||
      longitude == null ||
      capturedAt == null ||
      receivedAt == null ||
      !latitude.isFinite ||
      latitude < -90 ||
      latitude > 90 ||
      !longitude.isFinite ||
      longitude < -180 ||
      longitude > 180) {
    return null;
  }

  return CourierLocation(
    orderId: orderId,
    courierId: courierId,
    latitude: latitude,
    longitude: longitude,
    accuracyMeters: _readDouble(json['accuracyMeters']),
    heading: _readDouble(json['heading']),
    speedMetersPerSecond: _readDouble(json['speedMetersPerSecond']),
    capturedAt: capturedAt,
    receivedAt: receivedAt,
  );
}

Map<Object?, Object?>? _asMap(Object? value) {
  if (value is Map<Object?, Object?>) return value;
  return null;
}

String? _readString(Object? value) {
  if (value == null) return null;
  final normalized = value.toString().trim();
  return normalized.isEmpty ? null : normalized;
}

double? _readDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

DateTime? _readDateTime(Object? value) {
  if (value is DateTime) return value;
  return DateTime.tryParse(value?.toString() ?? '');
}
