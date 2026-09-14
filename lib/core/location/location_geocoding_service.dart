import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';

final locationGeocodingServiceProvider = Provider<LocationGeocodingService>((
  ref,
) {
  return PlatformLocationGeocodingService();
});

class GeocodedCoordinates {
  const GeocodedCoordinates({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

abstract class LocationGeocodingService {
  Future<GeocodedCoordinates?> coordinatesFromAddress(String address);

  Future<String?> addressFromCoordinates({
    required double latitude,
    required double longitude,
  });
}

class PlatformLocationGeocodingService implements LocationGeocodingService {
  PlatformLocationGeocodingService({Geocoding? geocoding})
    : _geocoding = geocoding ?? Geocoding();

  final Geocoding _geocoding;

  @override
  Future<GeocodedCoordinates?> coordinatesFromAddress(String address) async {
    final normalizedAddress = address.trim();
    if (normalizedAddress.isEmpty) return null;

    final locations = await _geocoding.locationFromAddress(normalizedAddress);
    if (locations.isEmpty) return null;
    final location = locations.first;
    return GeocodedCoordinates(
      latitude: location.latitude,
      longitude: location.longitude,
    );
  }

  @override
  Future<String?> addressFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    final placemarks = await _geocoding.placemarkFromCoordinates(
      latitude,
      longitude,
    );
    if (placemarks.isEmpty) return null;
    return formatPlacemarkAddress(placemarks.first);
  }
}

String? formatPlacemarkAddress(Placemark placemark) {
  final parts = <String>[];
  final normalizedParts = <String>{};

  void addPart(String? value) {
    final part = value?.trim();
    if (part == null || part.isEmpty || part.toLowerCase() == 'null') return;
    final normalized = part.toLowerCase();
    if (!normalizedParts.add(normalized)) return;
    parts.add(part);
  }

  addPart(placemark.street);
  addPart(placemark.subLocality);
  addPart(placemark.locality);
  addPart(placemark.administrativeArea);
  addPart(placemark.postalCode);

  return parts.isEmpty ? null : parts.join(', ');
}
