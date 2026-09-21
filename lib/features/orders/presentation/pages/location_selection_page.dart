import 'dart:async';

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
  bool _isResolvingAddress = false;
  String? _resolvedAddress;
  bool _addressLookupFailed = false;
  Timer? _geocodingDebounce;
  int _geocodingRequest = 0;
  LatLng? _lastResolvedCandidate;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    final initialLocation = widget.initialLocation;
    _candidate = initialLocation == null
        ? widget.fallbackCenter
        : LatLng(initialLocation.latitude, initialLocation.longitude);
    _resolvedAddress = initialLocation?.formattedAddress?.trim();
    _lastResolvedCandidate = _resolvedAddress?.isNotEmpty == true
        ? _candidate
        : null;
    if (initialLocation != null && _resolvedAddress == null) {
      _scheduleAddressLookup();
    }
  }

  @override
  void dispose() {
    _geocodingDebounce?.cancel();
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
                _updateCandidate(point);
              },
              onPositionChanged: (camera, hasGesture) {
                if (!hasGesture || camera.center == _candidate) return;
                _updateCandidate(camera.center);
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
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
                            'Mueve el mapa hasta ubicar el pin en el lugar correcto.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _AddressPreview(
                      isResolving: _isResolvingAddress,
                      address: _resolvedAddress,
                      lookupFailed: _addressLookupFailed,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: AppBottomActionBar(
        leading: Text(
          _resolvedAddress == null
              ? 'Puedes confirmar la ubicación aunque no encontremos una dirección exacta.'
              : 'Usaremos esta dirección junto con las coordenadas seleccionadas.',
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

  void _updateCandidate(LatLng point) {
    if (_candidate == point) return;
    setState(() {
      _candidate = point;
      _resolvedAddress = null;
      _addressLookupFailed = false;
      _lastResolvedCandidate = null;
    });
    _scheduleAddressLookup();
  }

  void _scheduleAddressLookup() {
    _geocodingDebounce?.cancel();
    final candidate = _candidate;
    final request = ++_geocodingRequest;
    _geocodingDebounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted || request != _geocodingRequest) return;
      setState(() {
        _isResolvingAddress = true;
        _addressLookupFailed = false;
      });
      String? address;
      var failed = false;
      try {
        address = await ref
            .read(locationGeocodingServiceProvider)
            .addressFromCoordinates(
              latitude: candidate.latitude,
              longitude: candidate.longitude,
            );
      } catch (_) {
        failed = true;
      }
      if (!mounted || request != _geocodingRequest || _candidate != candidate) {
        return;
      }
      setState(() {
        _isResolvingAddress = false;
        _resolvedAddress = address?.trim().isEmpty == true
            ? null
            : address?.trim();
        _addressLookupFailed = failed || _resolvedAddress == null;
        _lastResolvedCandidate = candidate;
      });
    });
  }

  Future<void> _confirmLocation() async {
    if (_isConfirming) return;
    setState(() => _isConfirming = true);

    String? formattedAddress = _candidate == _lastResolvedCandidate
        ? _resolvedAddress
        : null;
    try {
      _geocodingDebounce?.cancel();
      formattedAddress ??= await ref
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

class _AddressPreview extends StatelessWidget {
  const _AddressPreview({
    required this.isResolving,
    required this.address,
    required this.lookupFailed,
  });

  final bool isResolving;
  final String? address;
  final bool lookupFailed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (isResolving) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: const [
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: AppSpacing.sm),
          Flexible(child: Text('Buscando una dirección…')),
        ],
      );
    }

    final hasAddress = address != null && address!.isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          hasAddress ? Icons.location_on_outlined : Icons.location_searching,
          size: 18,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            hasAddress
                ? 'Ubicación seleccionada · $address'
                : lookupFailed
                ? 'No encontramos una dirección exacta. Puedes confirmar el punto.'
                : 'Selecciona una ubicación para buscar su dirección.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
