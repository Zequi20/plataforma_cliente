import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/location/location_geocoding_service.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../models/selected_location.dart';

class LocationSelectionPage extends ConsumerStatefulWidget {
  const LocationSelectionPage({
    super.key,
    required this.title,
    required this.fallbackCenter,
    this.initialLocation,
  });

  final String title;
  final LatLng fallbackCenter;
  final SelectedLocation? initialLocation;

  @override
  ConsumerState<LocationSelectionPage> createState() =>
      _LocationSelectionPageState();
}

class _LocationSelectionPageState extends ConsumerState<LocationSelectionPage> {
  late final MapController _mapController;
  late LatLng _candidate;
  bool _isConfirming = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    final initialLocation = widget.initialLocation;
    _candidate = initialLocation == null
        ? widget.fallbackCenter
        : LatLng(initialLocation.latitude, initialLocation.longitude);
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        key: const ValueKey('location_selection_map'),
        children: <Widget>[
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _candidate,
              initialZoom: 16,
              onTap: (_, point) {
                _mapController.move(point, _mapController.camera.zoom);
                setState(() => _candidate = point);
              },
              onPositionChanged: (camera, hasGesture) {
                if (!hasGesture || camera.center == _candidate) return;
                setState(() => _candidate = camera.center);
              },
            ),
            children: <Widget>[
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.y4pido.app',
              ),
            ],
          ),
          Center(
            child: IgnorePointer(
              child: Transform.translate(
                offset: const Offset(0, -21),
                child: Icon(
                  Icons.location_pin,
                  key: const ValueKey('location_selection_center_pin'),
                  size: 48,
                  color: theme.colorScheme.primary,
                  shadows: <Shadow>[
                    Shadow(
                      color: theme.colorScheme.shadow.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                margin: const EdgeInsets.all(AppSpacing.lg),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(AppRadii.medium),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.open_with_rounded,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    const Flexible(
                      child: Text(
                        'Mueve el mapa hasta que el marcador quede sobre el lugar.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: AppBottomActionBar(
        leading: const Text(
          'La dirección se obtendrá al confirmar. Si no está disponible, conservaremos el punto.',
        ),
        trailing: FilledButton.icon(
          key: const ValueKey('confirm_selected_location'),
          onPressed: _isConfirming ? null : _confirmLocation,
          icon: _isConfirming
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded),
          label: const Text('Confirmar ubicación'),
        ),
      ),
    );
  }

  Future<void> _confirmLocation() async {
    if (_isConfirming) return;
    setState(() => _isConfirming = true);

    String? formattedAddress;
    try {
      formattedAddress = await ref
          .read(locationGeocodingServiceProvider)
          .addressFromCoordinates(
            latitude: _candidate.latitude,
            longitude: _candidate.longitude,
          );
    } catch (_) {
      formattedAddress = null;
    }

    if (!mounted) return;
    Navigator.of(context).pop(
      SelectedLocation(
        latitude: _candidate.latitude,
        longitude: _candidate.longitude,
        formattedAddress: formattedAddress,
      ),
    );
  }
}
