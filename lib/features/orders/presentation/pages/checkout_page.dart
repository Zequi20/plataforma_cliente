import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/device_location_service.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/entities/product.dart';
import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';
import '../viewmodels/orders_viewmodel.dart';

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({
    super.key,
    required this.commerce,
    required this.lines,
    this.orderIdToUpdate,
    this.orderVersionToUpdate,
  });

  final Commerce commerce;
  final List<CheckoutLine> lines;
  final String? orderIdToUpdate;
  final int? orderVersionToUpdate;

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

enum _CheckoutItemProfile {
  products,
  services,
  mixed;

  bool get isServiceOnly => this == _CheckoutItemProfile.services;
  bool get hasServices => this != _CheckoutItemProfile.products;
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  static const double _deliveryFee = 7000;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  bool _isSubmitting = false;
  bool _isRequestingLocation = false;
  bool _didAutoCaptureLocation = false;
  DeliveryLocation? _deliveryLocation;
  OrderFulfillmentType _fulfillmentType = OrderFulfillmentType.delivery;
  bool get _isUpdatingOrder =>
      (widget.orderIdToUpdate?.trim().isNotEmpty ?? false);
  _CheckoutItemProfile get _itemProfile {
    final hasProducts = widget.lines.any((line) => line.product.type.isProduct);
    final hasServices = widget.lines.any((line) => line.product.type.isService);
    if (hasProducts && hasServices) return _CheckoutItemProfile.mixed;
    if (hasServices) return _CheckoutItemProfile.services;
    return _CheckoutItemProfile.products;
  }

  double get _subtotal {
    return widget.lines.fold<double>(
      0,
      (sum, line) => sum + (line.product.price * line.quantity),
    );
  }

  bool get _shouldChargeDeliveryFee =>
      !_isUpdatingOrder && _fulfillmentType == OrderFulfillmentType.delivery;

  double get _total =>
      _subtotal + (_shouldChargeDeliveryFee ? _deliveryFee : 0);

  bool get _supportsDeliveryFulfillment =>
      _supportsFulfillmentType(OrderFulfillmentType.delivery);

  bool get _supportsPickupFulfillment =>
      _supportsFulfillmentType(OrderFulfillmentType.pickup);

  bool get _hasCompatibleFulfillmentType =>
      _supportsDeliveryFulfillment || _supportsPickupFulfillment;

  String get _orderCurrency {
    if (widget.lines.isEmpty) return 'PYG';
    final normalizedCurrency = widget.lines.first.product.currency
        .trim()
        .toUpperCase();
    if (normalizedCurrency.isNotEmpty) return normalizedCurrency;
    return 'PYG';
  }

  @override
  void initState() {
    super.initState();
    _fulfillmentType = _resolveInitialFulfillmentType();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoCaptureLocationOnLoad();
    });
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Iterable<Product> get _serviceProducts sync* {
    for (final line in widget.lines) {
      if (line.product.type.isService) {
        yield line.product;
      }
    }
  }

  bool _supportsFulfillmentType(OrderFulfillmentType type) {
    for (final product in _serviceProducts) {
      final supportsMode = switch (type) {
        OrderFulfillmentType.delivery => product.serviceMode.supportsDelivery,
        OrderFulfillmentType.pickup => product.serviceMode.supportsLocal,
      };
      if (!supportsMode) return false;
    }
    return true;
  }

  OrderFulfillmentType _resolveInitialFulfillmentType() {
    if (_supportsDeliveryFulfillment) return OrderFulfillmentType.delivery;
    if (_supportsPickupFulfillment) return OrderFulfillmentType.pickup;
    return OrderFulfillmentType.pickup;
  }

  String? get _fulfillmentRestrictionMessage {
    if (_supportsDeliveryFulfillment && _supportsPickupFulfillment) return null;
    if (_supportsDeliveryFulfillment) {
      return 'Algunos servicios solo se realizan a domicilio.';
    }
    if (_supportsPickupFulfillment) {
      return 'Algunos servicios solo se realizan en local.';
    }
    return 'Tu selección combina servicios solo a domicilio y solo en local. '
        'Debes separarlos en pedidos distintos.';
  }

  String? _validateAddress(String? value) {
    if (!_fulfillmentType.requiresAddress) {
      return null;
    }
    if (_deliveryLocation != null) {
      return null;
    }
    return switch (_itemProfile) {
      _CheckoutItemProfile.products =>
        'Usa tu ubicación GPS para completar la dirección de entrega.',
      _CheckoutItemProfile.services =>
        'Usa tu ubicación GPS para completar la dirección del servicio.',
      _CheckoutItemProfile.mixed =>
        'Usa tu ubicación GPS para completar la dirección.',
    };
  }

  void _selectFulfillmentType(OrderFulfillmentType nextType) {
    if (_isUpdatingOrder) return;
    if (_fulfillmentType == nextType) return;
    if (_isSubmitting) return;
    if (!_supportsFulfillmentType(nextType)) return;

    setState(() {
      _fulfillmentType = nextType;
      if (!nextType.requiresAddress) {
        _addressController.clear();
        _deliveryLocation = null;
      }
    });
  }

  Future<void> _autoCaptureLocationOnLoad() async {
    if (!mounted || _didAutoCaptureLocation) return;
    if (_isUpdatingOrder || !_fulfillmentType.requiresAddress) return;

    _didAutoCaptureLocation = true;
    await _captureCurrentLocation();
  }

  Future<void> _captureCurrentLocation() async {
    if (_isSubmitting || _isRequestingLocation) return;

    setState(() {
      _isRequestingLocation = true;
    });

    try {
      final result = await ref
          .read(deviceLocationServiceProvider)
          .getCurrentLocation();
      if (!mounted) return;

      final gpsAddress = _gpsAddressFromCoordinates(
        latitude: result.latitude,
        longitude: result.longitude,
      );
      _addressController.text = gpsAddress;

      setState(() {
        _deliveryLocation = DeliveryLocation(
          latitude: result.latitude,
          longitude: result.longitude,
          accuracyMeters: result.accuracyMeters,
          capturedAt: result.capturedAt,
          addressLabel: gpsAddress,
          source: DeliveryLocationSource.gps,
        );
      });
      _formKey.currentState?.validate();
    } on DeviceLocationException catch (error) {
      if (!mounted) return;
      await showGenericErrorDialog(
        context,
        title: 'Ubicación no disponible',
        details: error.message,
      );
    } catch (_) {
      if (!mounted) return;
      await showGenericErrorDialog(
        context,
        title: 'Ubicación no disponible',
        details: 'No se pudo obtener tu ubicación actual. Intenta nuevamente.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isRequestingLocation = false;
        });
      }
    }
  }

  void _clearCapturedLocation() {
    if (_isSubmitting || _isRequestingLocation) return;
    _addressController.clear();
    setState(() {
      _deliveryLocation = null;
    });
  }

  String? _resolveSubmittedAddress() {
    if (!_fulfillmentType.requiresAddress) {
      return null;
    }
    final location = _deliveryLocation;
    if (location == null) return null;
    return _gpsAddressFromCoordinates(
      latitude: location.latitude,
      longitude: location.longitude,
    );
  }

  DeliveryLocation? _resolveSubmittedLocation(String? resolvedAddress) {
    if (!_fulfillmentType.requiresAddress) {
      return null;
    }
    final location = _deliveryLocation;
    if (location == null) {
      return null;
    }
    return location.copyWith(addressLabel: resolvedAddress);
  }

  String _formatCoordinate(double value) => value.toStringAsFixed(6);

  String _gpsAddressFromCoordinates({
    required double latitude,
    required double longitude,
  }) {
    return 'GPS ${_formatCoordinate(latitude)}, ${_formatCoordinate(longitude)}';
  }

  String get _locationSummary {
    final location = _deliveryLocation;
    if (location == null) return '';
    final base =
        '${_formatCoordinate(location.latitude)}, '
        '${_formatCoordinate(location.longitude)}';
    final accuracy = location.accuracyMeters;
    if (accuracy != null && accuracy.isFinite && accuracy > 0) {
      return '$base (±${accuracy.toStringAsFixed(0)} m)';
    }
    return base;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    if (!_isUpdatingOrder && !_hasCompatibleFulfillmentType) {
      await showGenericErrorDialog(
        context,
        title: 'Modalidad no disponible',
        details:
            'Los servicios seleccionados no comparten una modalidad de '
            'atención en común. Separa tu pedido y vuelve a intentar.',
      );
      return;
    }

    if (_isUpdatingOrder && !_canUpdateOrderVersion()) {
      await showGenericErrorDialog(
        context,
        title: 'Error al actualizar pedido',
        details: 'No se pudo obtener la versión actual del pedido.',
      );
      return;
    }

    if (!_isUpdatingOrder) {
      final formState = _formKey.currentState;
      if (formState == null || !formState.validate()) return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final items = <OrderItemInput>[
        for (final line in widget.lines)
          OrderItemInput(productId: line.product.id, quantity: line.quantity),
      ];
      final repository = ref.read(ordersRepositoryProvider);
      final orderIdToUpdate = widget.orderIdToUpdate?.trim();
      final orderVersionToUpdate = widget.orderVersionToUpdate;
      final submittedAddress = _resolveSubmittedAddress();
      final submittedLocation = _resolveSubmittedLocation(submittedAddress);
      final result = _isUpdatingOrder
          ? await repository.addItemsToOrder(
              orderId: orderIdToUpdate!,
              expectedVersion: orderVersionToUpdate!,
              items: items,
            )
          : await repository.createOrder(
              merchantId: widget.commerce.id,
              fulfillmentType: _fulfillmentType,
              currency: _orderCurrency,
              address: submittedAddress,
              deliveryLocation: submittedLocation,
              notes: _notesController.text,
              items: items,
            );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;

      final errorMessage = error is OrderCreationException
          ? error.message
          : _isUpdatingOrder
          ? 'No se pudo actualizar el pedido. Intenta nuevamente.'
          : 'No se pudo enviar el pedido. Intenta nuevamente.';
      await showGenericErrorDialog(
        context,
        title: _isUpdatingOrder
            ? 'Error al actualizar pedido'
            : 'Error en checkout',
        details: errorMessage,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  bool _canUpdateOrderVersion() {
    final orderId = widget.orderIdToUpdate?.trim();
    if (orderId == null || orderId.isEmpty) return false;
    return widget.orderVersionToUpdate != null;
  }

  String get _addressTitle {
    return switch (_itemProfile) {
      _CheckoutItemProfile.products => 'Dirección de entrega',
      _CheckoutItemProfile.services => 'Dirección del servicio',
      _CheckoutItemProfile.mixed => 'Dirección de entrega y servicio',
    };
  }

  String get _addressHint {
    return switch (_itemProfile) {
      _CheckoutItemProfile.products => 'Se completa automáticamente con GPS',
      _CheckoutItemProfile.services => 'Se completa automáticamente con GPS',
      _CheckoutItemProfile.mixed => 'Se completa automáticamente con GPS',
    };
  }

  @override
  Widget build(BuildContext context) {
    final totalLabel = _isUpdatingOrder ? 'Ítems' : 'Total';
    final totalAmount = _isUpdatingOrder ? _subtotal : _total;
    final confirmLabel = _isUpdatingOrder
        ? 'Agregar al pedido'
        : 'Confirmar pedido';
    final canConfirm = _isUpdatingOrder
        ? _canUpdateOrderVersion()
        : _hasCompatibleFulfillmentType;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isUpdatingOrder ? 'Agregar ítems' : 'Checkout'),
      ),
      body: AppGradientSurface(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppInsets.listPage,
            children: [
              _CommerceCard(commerce: widget.commerce),
              const SizedBox(height: 12),
              _CheckoutItemsCard(
                lines: widget.lines,
                showDeliveryFee: _shouldChargeDeliveryFee,
              ),
              if (!_isUpdatingOrder) ...[
                const SizedBox(height: 12),
                _FulfillmentTypeCard(
                  selectedType: _fulfillmentType,
                  enabled: !_isSubmitting,
                  itemProfile: _itemProfile,
                  allowsDelivery: _supportsDeliveryFulfillment,
                  allowsPickup: _supportsPickupFulfillment,
                  restrictionMessage: _fulfillmentRestrictionMessage,
                  onChanged: _selectFulfillmentType,
                ),
                if (_fulfillmentType.requiresAddress) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: AppInsets.card,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.location_on_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _addressTitle,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('checkout_address'),
                            controller: _addressController,
                            minLines: 1,
                            maxLines: 4,
                            decoration: InputDecoration(
                              labelText: 'Dirección',
                              hintText: _addressHint,
                              helperText: _deliveryLocation == null
                                  ? 'Este campo solo se completa con tu GPS.'
                                  : 'Ubicación GPS capturada.',
                            ),
                            validator: _validateAddress,
                            readOnly: true,
                            showCursor: false,
                            enabled: !_isSubmitting && !_isRequestingLocation,
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const ValueKey(
                              'checkout_use_current_location_button',
                            ),
                            onPressed: _isSubmitting || _isRequestingLocation
                                ? null
                                : _captureCurrentLocation,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: _isRequestingLocation
                                ? const SizedBox.square(
                                    dimension: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location_rounded),
                            label: Text(
                              _isRequestingLocation
                                  ? 'Obteniendo ubicación...'
                                  : _deliveryLocation == null
                                  ? 'Usar mi ubicación actual'
                                  : 'Actualizar ubicación actual',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          if (_deliveryLocation != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Coordenadas: $_locationSummary',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _clearCapturedLocation,
                                child: const Text('Quitar ubicación'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _CheckoutNotesCard(
                  controller: _notesController,
                  enabled: !_isSubmitting,
                  fulfillmentType: _fulfillmentType,
                  itemProfile: _itemProfile,
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
      bottomNavigationBar: AppBottomActionBar(
        leading: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(totalLabel, style: Theme.of(context).textTheme.titleSmall),
            Text(
              CurrencyFormatter.formatGuarani(totalAmount),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        trailing: FilledButton(
          key: const ValueKey('checkout_confirm_button'),
          onPressed: _isSubmitting || !canConfirm ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
          ),
          child: _isSubmitting
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                )
              : Text(confirmLabel),
        ),
      ),
    );
  }
}

class _FulfillmentTypeCard extends StatelessWidget {
  const _FulfillmentTypeCard({
    required this.selectedType,
    required this.enabled,
    required this.itemProfile,
    required this.allowsDelivery,
    required this.allowsPickup,
    required this.restrictionMessage,
    required this.onChanged,
  });

  final OrderFulfillmentType selectedType;
  final bool enabled;
  final _CheckoutItemProfile itemProfile;
  final bool allowsDelivery;
  final bool allowsPickup;
  final String? restrictionMessage;
  final ValueChanged<OrderFulfillmentType> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDelivery = selectedType == OrderFulfillmentType.delivery;
    final presentation = _FulfillmentPresentation.forProfile(itemProfile);
    final description = isDelivery
        ? presentation.deliveryDescription
        : presentation.pickupDescription;
    final canChooseDelivery = enabled && allowsDelivery;
    final canChoosePickup = enabled && allowsPickup;
    final restrictionText = restrictionMessage?.trim();
    final hasRestrictionText =
        restrictionText != null && restrictionText.isNotEmpty;

    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              presentation.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _FulfillmentOptionCard(
                    key: const ValueKey('checkout_fulfillment_delivery'),
                    selected: isDelivery,
                    enabled: canChooseDelivery,
                    icon: presentation.deliveryIcon,
                    title: presentation.deliveryLabel,
                    subtitle: allowsDelivery
                        ? presentation.deliveryTagline
                        : 'No disponible para estos servicios',
                    onTap: () => onChanged(OrderFulfillmentType.delivery),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _FulfillmentOptionCard(
                    key: const ValueKey('checkout_fulfillment_pickup'),
                    selected: !isDelivery,
                    enabled: canChoosePickup,
                    icon: presentation.pickupIcon,
                    title: presentation.pickupLabel,
                    subtitle: allowsPickup
                        ? presentation.pickupTagline
                        : 'No disponible para estos servicios',
                    onTap: () => onChanged(OrderFulfillmentType.pickup),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(description, style: Theme.of(context).textTheme.bodySmall),
            if (hasRestrictionText) ...[
              const SizedBox(height: 4),
              Text(
                restrictionText,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FulfillmentOptionCard extends StatelessWidget {
  const _FulfillmentOptionCard({
    super.key,
    required this.selected,
    required this.enabled,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final bool enabled;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedBorderColor = theme.colorScheme.primary;
    final selectedSurfaceColor = theme.colorScheme.primary.withValues(
      alpha: 0.1,
    );
    final disabledTextColor = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.65,
    );
    final normalBorderColor = enabled
        ? theme.colorScheme.outlineVariant
        : theme.colorScheme.outlineVariant.withValues(alpha: 0.65);
    final cardColor = enabled
        ? (selected ? selectedSurfaceColor : theme.colorScheme.surface)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35);
    final iconColor = enabled
        ? (selected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant)
        : disabledTextColor;
    final titleColor = enabled
        ? (selected ? theme.colorScheme.primary : null)
        : disabledTextColor;
    final subtitleColor = enabled ? null : disabledTextColor;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? selectedBorderColor : normalBorderColor,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(height: 8),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(color: titleColor),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FulfillmentPresentation {
  const _FulfillmentPresentation({
    required this.title,
    required this.deliveryLabel,
    required this.pickupLabel,
    required this.deliveryTagline,
    required this.pickupTagline,
    required this.deliveryDescription,
    required this.pickupDescription,
    required this.deliveryIcon,
    required this.pickupIcon,
  });

  final String title;
  final String deliveryLabel;
  final String pickupLabel;
  final String deliveryTagline;
  final String pickupTagline;
  final String deliveryDescription;
  final String pickupDescription;
  final IconData deliveryIcon;
  final IconData pickupIcon;

  factory _FulfillmentPresentation.forProfile(_CheckoutItemProfile profile) {
    return switch (profile) {
      _CheckoutItemProfile.products => const _FulfillmentPresentation(
        title: 'Modalidad de pedido',
        deliveryLabel: 'Delivery',
        pickupLabel: 'Pickup',
        deliveryTagline: 'Te lo llevamos',
        pickupTagline: 'Retiras en local',
        deliveryDescription:
            'Te llevamos el pedido a la dirección que indiques.',
        pickupDescription: 'Retiras tu pedido directamente en el local.',
        deliveryIcon: Icons.delivery_dining_rounded,
        pickupIcon: Icons.store_mall_directory_rounded,
      ),
      _CheckoutItemProfile.services => const _FulfillmentPresentation(
        title: 'Modalidad del servicio',
        deliveryLabel: 'A domicilio',
        pickupLabel: 'En local',
        deliveryTagline: 'Vamos hasta tu dirección',
        pickupTagline: 'Asistes al comercio',
        deliveryDescription:
            'Realizamos el servicio en la dirección que indiques.',
        pickupDescription:
            'Realizas el servicio directamente en el local del comercio.',
        deliveryIcon: Icons.home_work_rounded,
        pickupIcon: Icons.business_center_rounded,
      ),
      _CheckoutItemProfile.mixed => const _FulfillmentPresentation(
        title: 'Modalidad de entrega y servicio',
        deliveryLabel: 'Domicilio',
        pickupLabel: 'Retiro/local',
        deliveryTagline: 'Entrega + servicio en sitio',
        pickupTagline: 'Retiro + servicio en local',
        deliveryDescription:
            'Entregamos los productos y realizamos el servicio en tu dirección.',
        pickupDescription:
            'Retiras los productos y realizas el servicio en el local.',
        deliveryIcon: Icons.local_shipping_rounded,
        pickupIcon: Icons.local_activity_rounded,
      ),
    };
  }
}

class _CheckoutNotesCard extends StatelessWidget {
  const _CheckoutNotesCard({
    required this.controller,
    required this.enabled,
    required this.fulfillmentType,
    required this.itemProfile,
  });

  final TextEditingController controller;
  final bool enabled;
  final OrderFulfillmentType fulfillmentType;
  final _CheckoutItemProfile itemProfile;

  @override
  Widget build(BuildContext context) {
    final hintText = _notesHint(
      itemProfile: itemProfile,
      fulfillmentType: fulfillmentType,
    );

    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.notes_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Notas',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('checkout_notes'),
              controller: controller,
              minLines: 3,
              maxLines: 6,
              maxLength: 200,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              decoration: InputDecoration(
                labelText: 'Notas (opcional)',
                hintText: hintText,
              ),
              enabled: enabled,
            ),
          ],
        ),
      ),
    );
  }

  String _notesHint({
    required _CheckoutItemProfile itemProfile,
    required OrderFulfillmentType fulfillmentType,
  }) {
    if (itemProfile.isServiceOnly) {
      return fulfillmentType == OrderFulfillmentType.delivery
          ? 'Ej: horario preferido y referencia del lugar'
          : 'Ej: disponibilidad para realizar el servicio';
    }
    if (itemProfile.hasServices) {
      return fulfillmentType == OrderFulfillmentType.delivery
          ? 'Ej: dejar en portería y coordinar servicio desde las 18:00'
          : 'Ej: retiro rápido y servicio en local a las 19:00';
    }
    return fulfillmentType == OrderFulfillmentType.delivery
        ? 'Ej: tocar timbre, dejar en portería'
        : 'Ej: pasaré a retirar después de las 19:00';
  }
}

class _CommerceCard extends StatelessWidget {
  const _CommerceCard({required this.commerce});

  final Commerce commerce;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.storefront_outlined,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    commerce.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${commerce.category} • ~${commerce.deliveryMinutes} min',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckoutItemsCard extends StatelessWidget {
  const _CheckoutItemsCard({
    required this.lines,
    required this.showDeliveryFee,
  });

  static const double _deliveryFee = 7000;

  final List<CheckoutLine> lines;
  final bool showDeliveryFee;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = lines.fold<double>(
      0,
      (sum, line) => sum + (line.product.price * line.quantity),
    );
    final total = showDeliveryFee ? subtotal + _deliveryFee : subtotal;

    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text('Tu pedido', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        line.product.type.isService
                            ? Icons.calendar_month_rounded
                            : Icons.shopping_bag_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _lineTitle(line),
                            style: theme.textTheme.bodyMedium,
                          ),
                          if (line.product.type.isService &&
                              line.product.serviceDurationMinutes != null &&
                              line.product.serviceDurationMinutes! > 0)
                            Text(
                              'Duración estimada: ${line.product.serviceDurationMinutes} min',
                              style: theme.textTheme.bodySmall,
                            ),
                          if (line.product.type.isService)
                            Text(
                              'Modalidad: ${line.product.serviceMode.label}',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.formatGuarani(line.lineTotal),
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            const Divider(),
            _SummaryRow(
              label: 'Subtotal',
              value: CurrencyFormatter.formatGuarani(subtotal),
            ),
            if (showDeliveryFee) ...[
              const SizedBox(height: 4),
              _SummaryRow(
                label: 'Envío',
                value: CurrencyFormatter.formatGuarani(_deliveryFee),
              ),
            ],
            const SizedBox(height: 4),
            _SummaryRow(
              label: showDeliveryFee ? 'Total' : 'Ítems',
              value: CurrencyFormatter.formatGuarani(total),
              isEmphasized: true,
            ),
          ],
        ),
      ),
    );
  }

  String _lineTitle(CheckoutLine line) {
    if (line.product.type.isService) {
      if (line.quantity <= 1) return 'Reserva • ${line.product.name}';
      return '${line.quantity} reservas • ${line.product.name}';
    }
    return '${line.quantity} x ${line.product.name}';
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.isEmphasized = false,
  });

  final String label;
  final String value;
  final bool isEmphasized;

  @override
  Widget build(BuildContext context) {
    final textStyle = isEmphasized
        ? Theme.of(context).textTheme.titleSmall
        : Theme.of(context).textTheme.bodyMedium;

    return Row(
      children: [
        Expanded(child: Text(label, style: textStyle)),
        Text(value, style: textStyle),
      ],
    );
  }
}

class CheckoutLine {
  const CheckoutLine({required this.product, required this.quantity});

  final Product product;
  final int quantity;

  double get lineTotal => product.price * quantity;
}
