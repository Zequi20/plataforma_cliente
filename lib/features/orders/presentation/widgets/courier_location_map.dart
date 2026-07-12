import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/courier_location.dart';
import '../../domain/entities/delivery_location.dart';

class CourierLocationMap extends StatefulWidget {
  const CourierLocationMap({
    super.key,
    required this.location,
    this.userLocation,
  });

  final CourierLocation location;
  final DeliveryLocation? userLocation;

  @override
  State<CourierLocationMap> createState() => _CourierLocationMapState();
}

class _CourierLocationMapState extends State<CourierLocationMap> {
  static const double _initialZoom = 16;

  late final MapController _mapController;
  bool _isMapReady = false;

  LatLng get _courierPoint =>
      LatLng(widget.location.latitude, widget.location.longitude);

  LatLng? get _userPoint {
    final location = widget.userLocation;
    if (location == null) return null;
    return LatLng(location.latitude, location.longitude);
  }

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void didUpdateWidget(covariant CourierLocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final courierDidMove =
        oldWidget.location.latitude != widget.location.latitude ||
        oldWidget.location.longitude != widget.location.longitude;
    final userDidMove =
        oldWidget.userLocation?.latitude != widget.userLocation?.latitude ||
        oldWidget.userLocation?.longitude != widget.userLocation?.longitude;
    if ((!courierDidMove && !userDidMove) || !_isMapReady) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isMapReady) return;
      _showLocations();
    });
  }

  void _showLocations() {
    final userPoint = _userPoint;
    if (userPoint == null) {
      _mapController.move(_courierPoint, _mapController.camera.zoom);
      return;
    }

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([_courierPoint, userPoint]),
        padding: const EdgeInsets.all(48),
        maxZoom: _initialZoom,
      ),
    );
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final userPoint = _userPoint;

    return Semantics(
      label: userPoint == null
          ? 'Mapa con la ubicación actual del repartidor'
          : 'Mapa con las ubicaciones del repartidor y del usuario',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          key: const ValueKey('courier_location_map'),
          height: 200,
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _courierPoint,
              initialZoom: _initialZoom,
              minZoom: 4,
              maxZoom: 19,
              keepAlive: true,
              onMapReady: () {
                _isMapReady = true;
                if (userPoint != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _isMapReady) _showLocations();
                  });
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.y4pido_app',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    key: const ValueKey('courier_location_marker'),
                    point: _courierPoint,
                    width: 52,
                    height: 52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colorScheme.onPrimary,
                          width: 3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.shadow.withValues(alpha: 0.24),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.delivery_dining_rounded,
                        color: colorScheme.onPrimary,
                        size: 28,
                      ),
                    ),
                  ),
                  if (userPoint != null)
                    Marker(
                      key: const ValueKey('user_location_marker'),
                      point: userPoint,
                      width: 48,
                      height: 48,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colorScheme.tertiaryContainer,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorScheme.onTertiaryContainer,
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: colorScheme.shadow.withValues(alpha: 0.24),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.person_pin_circle_rounded,
                          color: colorScheme.onTertiaryContainer,
                          size: 27,
                        ),
                      ),
                    ),
                ],
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: SafeArea(
                  minimum: const EdgeInsets.all(4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colorScheme.surface.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        '© OpenStreetMap contributors',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
