import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/entities/courier_location.dart';

class CourierLocationMap extends StatefulWidget {
  const CourierLocationMap({super.key, required this.location});

  final CourierLocation location;

  @override
  State<CourierLocationMap> createState() => _CourierLocationMapState();
}

class _CourierLocationMapState extends State<CourierLocationMap> {
  static const double _initialZoom = 16;

  late final MapController _mapController;
  bool _isMapReady = false;

  LatLng get _courierPoint =>
      LatLng(widget.location.latitude, widget.location.longitude);

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void didUpdateWidget(covariant CourierLocationMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final didMove =
        oldWidget.location.latitude != widget.location.latitude ||
        oldWidget.location.longitude != widget.location.longitude;
    if (!didMove || !_isMapReady) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isMapReady) return;
      _mapController.move(_courierPoint, _mapController.camera.zoom);
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Semantics(
      label: 'Mapa con la ubicación actual del repartidor',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          key: const ValueKey('courier_location_map'),
          height: 240,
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
                ],
              ),
              SimpleAttributionWidget(
                source: const Text('OpenStreetMap contributors'),
                backgroundColor: colorScheme.surface.withValues(alpha: 0.88),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
