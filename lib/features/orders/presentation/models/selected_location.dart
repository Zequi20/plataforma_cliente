import 'package:flutter/foundation.dart';

@immutable
class SelectedLocation {
  const SelectedLocation({
    required this.latitude,
    required this.longitude,
    this.formattedAddress,
  });

  static const String mapFallbackLabel = 'Ubicación seleccionada en el mapa';

  final double latitude;
  final double longitude;
  final String? formattedAddress;

  String get displayAddress {
    final address = formattedAddress?.trim();
    return address == null || address.isEmpty ? mapFallbackLabel : address;
  }
}
