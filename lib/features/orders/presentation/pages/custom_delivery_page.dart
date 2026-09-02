import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/location/device_location_service.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../domain/entities/custom_delivery_request.dart';
import '../../domain/repositories/orders_repository.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';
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

  LatLng? _originPoint;
  LatLng? _destinationPoint;
  bool _isSubmitting = false;
  String? _capturingLocation;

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
    return Scaffold(
      appBar: AppBar(title: const Text('Pedido libre')),
      body: AppGradientSurface(
        child: Form(
          key: _formKey,
          child: ListView(
            key: const ValueKey('custom_delivery_form'),
            padding: appKeyboardAwareScrollPadding(context, AppInsets.listPage),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              _IntroCard(),
              const SizedBox(height: AppSpacing.md),
              _CustomLocationPicker(
                title: '¿Dónde retiramos?',
                description: 'Indica el local, casa o punto de retiro.',
                nameController: _originNameController,
                nameFieldKey: const ValueKey('custom_origin_name'),
                addressController: _originAddressController,
                addressFieldKey: const ValueKey('custom_origin_address'),
                point: _originPoint,
                fallbackCenter: _asuncionCenter,
                isCapturing: _capturingLocation == 'origin',
                currentLocationButtonKey: const ValueKey(
                  'custom_origin_current_location',
                ),
                onPointChanged: (point) => setState(() => _originPoint = point),
                onUseCurrentLocation: () =>
                    _captureCurrentLocation(origin: true),
              ),
              const SizedBox(height: AppSpacing.md),
              Card(
                child: Padding(
                  padding: AppInsets.card,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '¿Qué necesitas?',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppFocusScrollField(
                        child: TextFormField(
                          key: const ValueKey('custom_product_description'),
                          controller: _productController,
                          minLines: 3,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            labelText: 'Producto solicitado',
                            hintText: 'Ej.: Una estufa marca X, color negro',
                          ),
                          validator: _requiredField,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _CustomLocationPicker(
                title: '¿Dónde entregamos?',
                description: 'Marca el destino o usa tu ubicación actual.',
                addressController: _destinationAddressController,
                addressFieldKey: const ValueKey('custom_destination_address'),
                point: _destinationPoint,
                fallbackCenter: _originPoint ?? _asuncionCenter,
                isCapturing: _capturingLocation == 'destination',
                currentLocationButtonKey: const ValueKey(
                  'custom_destination_current_location',
                ),
                onPointChanged: (point) =>
                    setState(() => _destinationPoint = point),
                onUseCurrentLocation: () =>
                    _captureCurrentLocation(origin: false),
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
            ],
          ),
        ),
      ),
      bottomNavigationBar: AppBottomActionBar(
        leading: const Text(
          'El costo mostrado será estimado; el precio final se confirma después.',
        ),
        trailing: FilledButton(
          key: const ValueKey('submit_custom_delivery'),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Solicitar'),
        ),
      ),
    );
  }

  String? _requiredField(String? value) {
    return (value?.trim().isEmpty ?? true)
        ? 'Este campo es obligatorio.'
        : null;
  }

  Future<void> _captureCurrentLocation({required bool origin}) async {
    if (_capturingLocation != null) return;
    setState(() => _capturingLocation = origin ? 'origin' : 'destination');
    try {
      final location = await ref
          .read(deviceLocationServiceProvider)
          .getCurrentLocation();
      if (!mounted) return;
      setState(() {
        final point = LatLng(location.latitude, location.longitude);
        if (origin) {
          _originPoint = point;
        } else {
          _destinationPoint = point;
        }
      });
    } on DeviceLocationException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _capturingLocation = null);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_originPoint == null || _destinationPoint == null) {
      _showMessage(
        'Selecciona en el mapa dónde retiramos y dónde entregamos tu pedido.',
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final request = CustomDeliveryRequest(
        origin: CustomDeliveryLocation(
          label: _originNameController.text.trim(),
          address: _nullableText(_originAddressController.text),
          latitude: _originPoint!.latitude,
          longitude: _originPoint!.longitude,
        ),
        productDescription: _productController.text.trim(),
        destination: CustomDeliveryLocation(
          address: _nullableText(_destinationAddressController.text),
          latitude: _destinationPoint!.latitude,
          longitude: _destinationPoint!.longitude,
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
              : 'Delivery estimado: ${CurrencyFormatter.formatGuarani(estimate)}. '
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

  void _showMessage(String message) {
    if (!mounted) return;
    AppToast.show(context, message: message, type: AppToastType.error);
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
              Icons.local_shipping_outlined,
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
    required this.point,
    required this.fallbackCenter,
    required this.isCapturing,
    required this.currentLocationButtonKey,
    required this.onPointChanged,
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
  final LatLng? point;
  final LatLng fallbackCenter;
  final bool isCapturing;
  final Key currentLocationButtonKey;
  final ValueChanged<LatLng> onPointChanged;
  final VoidCallback onUseCurrentLocation;

  @override
  Widget build(BuildContext context) {
    final center = point ?? fallbackCenter;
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
                    labelText: 'Nombre del local u origen',
                    hintText: 'Ej.: Negocio X o Casa X',
                  ),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Este campo es obligatorio.'
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            AppFocusScrollField(
              child: TextFormField(
                key: addressFieldKey,
                controller: addressController,
                decoration: const InputDecoration(
                  labelText: 'Dirección o referencia (opcional)',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.medium),
              child: SizedBox(
                height: 190,
                child: FlutterMap(
                  key: ValueKey('${center.latitude}:${center.longitude}'),
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: 14,
                    onTap: (_, selectedPoint) => onPointChanged(selectedPoint),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.y4pido.app',
                    ),
                    if (point != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: point!,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.location_pin,
                              size: 42,
                              color: Colors.red,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    point == null
                        ? 'Toca el mapa para marcar el punto.'
                        : '${point!.latitude.toStringAsFixed(6)}, ${point!.longitude.toStringAsFixed(6)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton.icon(
                  key: currentLocationButtonKey,
                  onPressed: isCapturing ? null : onUseCurrentLocation,
                  icon: isCapturing
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_outlined),
                  label: const Text('Mi ubicación'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
