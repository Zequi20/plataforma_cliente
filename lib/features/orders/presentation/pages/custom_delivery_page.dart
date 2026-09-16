import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/location/device_location_service.dart';
import '../../../../core/location/location_geocoding_service.dart';
import '../../../../core/ui/app_theme.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../domain/entities/custom_delivery_request.dart';
import '../../domain/repositories/orders_repository.dart';
import '../models/selected_location.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';
import 'location_selection_page.dart';
import 'order_tracking_page.dart';

class CustomDeliveryPage extends ConsumerStatefulWidget {
  const CustomDeliveryPage({super.key});

  @override
  ConsumerState<CustomDeliveryPage> createState() => _CustomDeliveryPageState();
}

class _CustomDeliveryPageState extends ConsumerState<CustomDeliveryPage> {
  static const LatLng _asuncionCenter = LatLng(-25.2867, -57.647);

  final _formKey = GlobalKey<FormState>();
  final _originNameController = TextEditingController();
  final _originAddressController = TextEditingController();
  final _productController = TextEditingController();
  final _destinationAddressController = TextEditingController();
  final _notesController = TextEditingController();
  final _phoneController = TextEditingController();

  SelectedLocation? _originLocation;
  SelectedLocation? _destinationLocation;
  bool _isSubmitting = false;
  String? _locationOperation;

  @override
  void dispose() {
    _originNameController.dispose();
    _originAddressController.dispose();
    _productController.dispose();
    _destinationAddressController.dispose();
    _notesController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _themeForCustomDelivery(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('Pedido libre')),
        body: AppGradientSurface(
          child: KeyedSubtree(
            key: const ValueKey('custom_delivery_form'),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: appKeyboardAwareScrollPadding(
                  context,
                  AppInsets.listPage,
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  _IntroCard(),
                  const SizedBox(height: AppSpacing.md),
                  _CustomLocationPicker(
                    title: 'Retirar en',
                    description: 'Indica dónde debemos retirar tu pedido.',
                    nameController: _originNameController,
                    nameFieldKey: const ValueKey('custom_origin_name'),
                    addressController: _originAddressController,
                    addressFieldKey: const ValueKey('custom_origin_address'),
                    searchButtonKey: const ValueKey('custom_origin_search'),
                    mapButtonKey: const ValueKey('custom_origin_select_map'),
                    mapPreviewKey: const ValueKey('custom_origin_map_preview'),
                    location: _originLocation,
                    fallbackCenter: _asuncionCenter,
                    isBusy: _isLocationBusy(origin: true),
                    currentLocationButtonKey: const ValueKey(
                      'custom_origin_current_location',
                    ),
                    onAddressChanged: (value) =>
                        _clearLocationAfterAddressEdit(value, origin: true),
                    onSearchAddress: () => _searchAddress(origin: true),
                    onOpenMap: () => _openLocationMap(origin: true),
                    onUseCurrentLocation: () =>
                        _captureCurrentLocation(origin: true),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _CustomLocationPicker(
                    title: 'Entregar en',
                    description: 'Indica dónde debemos entregar tu pedido.',
                    addressController: _destinationAddressController,
                    addressFieldKey: const ValueKey(
                      'custom_destination_address',
                    ),
                    searchButtonKey: const ValueKey(
                      'custom_destination_search',
                    ),
                    mapButtonKey: const ValueKey(
                      'custom_destination_select_map',
                    ),
                    mapPreviewKey: const ValueKey(
                      'custom_destination_map_preview',
                    ),
                    location: _destinationLocation,
                    fallbackCenter:
                        _latLngFromLocation(_originLocation) ?? _asuncionCenter,
                    isBusy: _isLocationBusy(origin: false),
                    currentLocationButtonKey: const ValueKey(
                      'custom_destination_current_location',
                    ),
                    onAddressChanged: (value) =>
                        _clearLocationAfterAddressEdit(value, origin: false),
                    onSearchAddress: () => _searchAddress(origin: false),
                    onOpenMap: () => _openLocationMap(origin: false),
                    onUseCurrentLocation: () =>
                        _captureCurrentLocation(origin: false),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _OrderDetailsSection(
                    controller: _productController,
                    validator: _requiredField,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: Padding(
                      padding: AppInsets.card,
                      child: Column(
                        children: [
                          AppFocusScrollField(
                            child: TextFormField(
                              key: const ValueKey('custom_contact_phone'),
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Teléfono de contacto',
                                hintText: '+595 981 123456',
                              ),
                              validator: (value) {
                                final phone = value?.trim() ?? '';
                                if (phone.length < 6) {
                                  return 'Ingresa un teléfono válido.';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppFocusScrollField(
                            child: TextFormField(
                              key: const ValueKey('custom_notes'),
                              controller: _notesController,
                              minLines: 2,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                labelText: 'Observaciones (opcional)',
                                hintText:
                                    'Ej.: Si no hay esa marca, consultar antes',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _CustomDeliverySummary(
                    origin: _originLocation?.displayAddress,
                    destination: _destinationLocation?.displayAddress,
                    detailsController: _productController,
                    notesController: _notesController,
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: AppBottomActionBar(
          leading: const Text(
            'Revisa los datos antes de solicitar. El precio final se confirma después.',
          ),
          trailing: FilledButton(
            key: const ValueKey('submit_custom_delivery'),
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Solicitar delivery'),
          ),
        ),
      ),
    );
  }

  ThemeData _themeForCustomDelivery(BuildContext context) {
    return AppTheme.elPonceLightTheme(Theme.of(context));
  }

  String? _requiredField(String? value) {
    return (value?.trim().isEmpty ?? true)
        ? 'Este campo es obligatorio.'
        : null;
  }

  bool _isLocationBusy({required bool origin}) {
    return _locationOperation == (origin ? 'origin' : 'destination');
  }

  LatLng? _latLngFromLocation(SelectedLocation? location) {
    if (location == null) return null;
    return LatLng(location.latitude, location.longitude);
  }

  void _clearLocationAfterAddressEdit(String value, {required bool origin}) {
    final location = origin ? _originLocation : _destinationLocation;
    if (location == null || value.trim() == location.displayAddress) return;
    setState(() {
      if (origin) {
        _originLocation = null;
      } else {
        _destinationLocation = null;
      }
    });
  }

  Future<void> _searchAddress({required bool origin}) async {
    if (_locationOperation != null) return;
    final controller = origin
        ? _originAddressController
        : _destinationAddressController;
    final address = controller.text.trim();
    if (address.isEmpty) {
      _showMessage(
        'Escribe una dirección o referencia para buscarla.',
        type: AppToastType.info,
      );
      return;
    }

    setState(() => _locationOperation = origin ? 'origin' : 'destination');
    try {
      final coordinates = await ref
          .read(locationGeocodingServiceProvider)
          .coordinatesFromAddress(address);
      if (!mounted) return;
      if (coordinates == null) {
        _showMessage(
          'No encontramos esa dirección. Revisa el texto o selecciónala en el mapa.',
          type: AppToastType.info,
        );
        return;
      }
      await _openLocationMap(
        origin: origin,
        initialLocation: SelectedLocation(
          latitude: coordinates.latitude,
          longitude: coordinates.longitude,
          formattedAddress: address,
        ),
      );
    } catch (_) {
      _showMessage(
        'No pudimos buscar la dirección ahora. Puedes seleccionarla en el mapa.',
        type: AppToastType.info,
      );
    } finally {
      if (mounted) setState(() => _locationOperation = null);
    }
  }

  Future<void> _captureCurrentLocation({required bool origin}) async {
    if (_locationOperation != null) return;
    setState(() => _locationOperation = origin ? 'origin' : 'destination');
    try {
      final location = await ref
          .read(deviceLocationServiceProvider)
          .getCurrentLocation();
      if (!mounted) return;
      await _openLocationMap(
        origin: origin,
        initialLocation: SelectedLocation(
          latitude: location.latitude,
          longitude: location.longitude,
        ),
      );
    } on DeviceLocationException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _locationOperation = null);
    }
  }

  Future<void> _openLocationMap({
    required bool origin,
    SelectedLocation? initialLocation,
  }) async {
    final currentLocation = origin ? _originLocation : _destinationLocation;
    final fallbackCenter = origin
        ? _asuncionCenter
        : _latLngFromLocation(_originLocation) ?? _asuncionCenter;
    final selected = await Navigator.of(context).push<SelectedLocation>(
      MaterialPageRoute<SelectedLocation>(
        builder: (_) => LocationSelectionPage(
          title: origin ? 'Seleccionar retiro' : 'Seleccionar entrega',
          fallbackCenter: fallbackCenter,
          initialLocation: initialLocation ?? currentLocation,
        ),
      ),
    );
    if (!mounted || selected == null) return;

    final controller = origin
        ? _originAddressController
        : _destinationAddressController;
    controller.text = selected.displayAddress;
    setState(() {
      if (origin) {
        _originLocation = selected;
      } else {
        _destinationLocation = selected;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final originLocation = _originLocation;
    final destinationLocation = _destinationLocation;
    if (originLocation == null || destinationLocation == null) {
      _showMessage('Confirma dónde retiramos y dónde entregamos tu pedido.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final request = CustomDeliveryRequest(
        origin: CustomDeliveryLocation(
          label: _originNameController.text.trim(),
          address: originLocation.displayAddress,
          latitude: originLocation.latitude,
          longitude: originLocation.longitude,
        ),
        productDescription: _productController.text.trim(),
        destination: CustomDeliveryLocation(
          address: destinationLocation.displayAddress,
          latitude: destinationLocation.latitude,
          longitude: destinationLocation.longitude,
        ),
        contactPhone: _phoneController.text.trim(),
      );
      final result = await ref
          .read(ordersRepositoryProvider)
          .createCustomOrder(
            request: request,
            notes: _nullableText(_notesController.text),
          );
      ref.invalidate(ordersHistoryViewModelProvider);
      if (!mounted) return;
      await _showCreatedDialog(result);
    } on OrderCreationException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _showCreatedDialog(OrderCreationResult result) async {
    final estimate = result.estimatedDeliveryCost;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pedido libre registrado'),
        content: Text(
          estimate == null
              ? 'Buscaremos un repartidor. El precio final queda pendiente de confirmación.'
              : 'Costo estimado de entrega: ${CurrencyFormatter.formatGuarani(estimate)}. '
                    'El precio final queda pendiente de confirmación.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    final orderId = result.orderId;
    if (!mounted || orderId == null || orderId.isEmpty) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => OrderTrackingPage(orderId: orderId),
      ),
    );
  }

  String? _nullableText(String value) {
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  void _showMessage(String message, {AppToastType type = AppToastType.error}) {
    if (!mounted) return;
    AppToast.show(context, message: message, type: type);
  }
}

class _OrderDetailsSection extends StatelessWidget {
  const _OrderDetailsSection({
    required this.controller,
    required this.validator,
  });

  final TextEditingController controller;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Qué debemos retirar?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Cuéntale al repartidor qué debe transportar o comprar.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            AppFocusScrollField(
              child: TextFormField(
                key: const ValueKey('custom_product_description'),
                controller: controller,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Detalle del pedido',
                  hintText: 'Ej.: retirar un paquete a nombre de Juan Pérez',
                ),
                validator: validator,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomDeliverySummary extends StatelessWidget {
  const _CustomDeliverySummary({
    required this.origin,
    required this.destination,
    required this.detailsController,
    required this.notesController,
  });

  final String? origin;
  final String? destination;
  final TextEditingController detailsController;
  final TextEditingController notesController;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([detailsController, notesController]),
      builder: (context, _) {
        final theme = Theme.of(context);
        return Card(
          child: Padding(
            padding: AppInsets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Resumen', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.md),
                _SummaryRow(label: 'Retiro', value: origin),
                _SummaryRow(label: 'Entrega', value: destination),
                _SummaryRow(label: 'Pedido', value: detailsController.text),
                if (notesController.text.trim().isNotEmpty)
                  _SummaryRow(
                    label: 'Indicaciones',
                    value: notesController.text,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedValue = value?.trim();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              resolvedValue == null || resolvedValue.isEmpty
                  ? 'Pendiente'
                  : resolvedValue,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.delivery_dining_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Text(
                'Pide algo de cualquier local o ubicación. Stock, precio y disponibilidad están sujetos a confirmación.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomLocationPicker extends StatelessWidget {
  const _CustomLocationPicker({
    required this.title,
    required this.description,
    required this.addressController,
    required this.addressFieldKey,
    required this.searchButtonKey,
    required this.mapButtonKey,
    required this.mapPreviewKey,
    required this.location,
    required this.fallbackCenter,
    required this.isBusy,
    required this.currentLocationButtonKey,
    required this.onAddressChanged,
    required this.onSearchAddress,
    required this.onOpenMap,
    required this.onUseCurrentLocation,
    this.nameController,
    this.nameFieldKey,
  });

  final String title;
  final String description;
  final TextEditingController? nameController;
  final Key? nameFieldKey;
  final TextEditingController addressController;
  final Key addressFieldKey;
  final Key searchButtonKey;
  final Key mapButtonKey;
  final Key mapPreviewKey;
  final SelectedLocation? location;
  final LatLng fallbackCenter;
  final bool isBusy;
  final Key currentLocationButtonKey;
  final ValueChanged<String> onAddressChanged;
  final VoidCallback onSearchAddress;
  final VoidCallback onOpenMap;
  final VoidCallback onUseCurrentLocation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final center = location == null
        ? fallbackCenter
        : LatLng(location!.latitude, location!.longitude);
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(description, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.md),
            if (nameController != null) ...[
              AppFocusScrollField(
                child: TextFormField(
                  key: nameFieldKey,
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del lugar (opcional)',
                    hintText: 'Ej.: Ferretería Central',
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            AppFocusScrollField(
              child: TextFormField(
                key: addressFieldKey,
                controller: addressController,
                textInputAction: TextInputAction.search,
                onChanged: onAddressChanged,
                onFieldSubmitted: (_) => onSearchAddress(),
                decoration: InputDecoration(
                  labelText: 'Dirección o referencia',
                  hintText: 'Ej.: Av. España 1234, Asunción',
                  suffixIcon: IconButton(
                    key: searchButtonKey,
                    onPressed: isBusy ? null : onSearchAddress,
                    tooltip: 'Buscar dirección',
                    icon: isBusy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search_rounded),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.medium),
              child: SizedBox(
                height: 190,
                child: FlutterMap(
                  key: mapPreviewKey,
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: 14,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.y4pido.app',
                    ),
                    if (location != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: center,
                            width: 44,
                            height: 44,
                            child: Icon(
                              Icons.location_pin,
                              size: 42,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: location == null
                    ? theme.colorScheme.surfaceContainerHighest
                    : theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: Row(
                children: [
                  Icon(
                    location == null
                        ? Icons.location_searching_rounded
                        : Icons.check_circle_rounded,
                    color: location == null
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      location?.displayAddress ??
                          'Aún no confirmaste una ubicación.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  key: mapButtonKey,
                  onPressed: isBusy ? null : onOpenMap,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    location == null
                        ? 'Seleccionar en el mapa'
                        : 'Ajustar en el mapa',
                  ),
                ),
                TextButton.icon(
                  key: currentLocationButtonKey,
                  onPressed: isBusy ? null : onUseCurrentLocation,
                  icon: isBusy
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_outlined),
                  label: const Text('Usar mi ubicación'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
