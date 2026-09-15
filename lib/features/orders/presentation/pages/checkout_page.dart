import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/device_location_service.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/entities/product.dart';
import '../../../catalog/domain/repositories/catalog_repository.dart';
import '../../../catalog/presentation/viewmodels/catalog_viewmodel.dart';
import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';
import '../models/order_checkout_result.dart';
import '../viewmodels/orders_viewmodel.dart';

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({
    super.key,
    required this.commerce,
    required this.lines,
    this.orderIdToUpdate,
    this.orderVersionToUpdate,
    this.onCartChanged,
  });

  final Commerce commerce;
  final List<CheckoutLine> lines;
  final String? orderIdToUpdate;
  final int? orderVersionToUpdate;
  final ValueChanged<List<CheckoutLine>>? onCartChanged;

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

  late List<CheckoutLine> _lines;
  bool _isSubmitting = false;
  bool _isCheckingAvailability = true;
  bool _hasVerifiedAvailability = false;
  bool _isRequestingLocation = false;
  bool _didAutoCaptureLocation = false;
  Map<String, String> _availabilityIssues = const <String, String>{};
  String? _availabilityError;
  DeliveryLocation? _deliveryLocation;
  OrderFulfillmentType _fulfillmentType = OrderFulfillmentType.delivery;
  bool get _isUpdatingOrder =>
      (widget.orderIdToUpdate?.trim().isNotEmpty ?? false);
  _CheckoutItemProfile get _itemProfile {
    final hasProducts = _lines.any((line) => line.product.type.isProduct);
    final hasServices = _lines.any((line) => line.product.type.isService);
    if (hasProducts && hasServices) return _CheckoutItemProfile.mixed;
    if (hasServices) return _CheckoutItemProfile.services;
    return _CheckoutItemProfile.products;
  }

  double get _subtotal {
    return _lines
        .where((line) => !_availabilityIssues.containsKey(line.product.id))
        .fold<double>(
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
    if (_lines.isEmpty) return 'PYG';
    final normalizedCurrency = _lines.first.product.currency
        .trim()
        .toUpperCase();
    if (normalizedCurrency.isNotEmpty) return normalizedCurrency;
    return 'PYG';
  }

  @override
  void initState() {
    super.initState();
    _lines = List<CheckoutLine>.of(widget.lines);
    _fulfillmentType = _resolveInitialFulfillmentType();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoCaptureLocationOnLoad();
      _revalidateAvailability();
    });
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Iterable<Product> get _serviceProducts sync* {
    for (final line in _lines) {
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
        'Usa tu ubicación actual para completar la dirección de entrega.',
      _CheckoutItemProfile.services =>
        'Usa tu ubicación actual para completar la dirección del servicio.',
      _CheckoutItemProfile.mixed =>
        'Usa tu ubicación actual para completar la dirección.',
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
      _addressController.text = 'Ubicación actual seleccionada';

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

  Future<bool> _revalidateAvailability({bool showFailureDialog = false}) async {
    if (_lines.isEmpty) {
      if (mounted) {
        setState(() {
          _isCheckingAvailability = false;
          _hasVerifiedAvailability = false;
          _availabilityIssues = const <String, String>{};
          _availabilityError = null;
        });
      }
      return false;
    }

    final checkedProductIds = <String>[
      for (final line in _lines) line.product.id,
    ];
    setState(() {
      _isCheckingAvailability = true;
      _hasVerifiedAvailability = false;
      _availabilityError = null;
    });

    try {
      final checks = await ref
          .read(catalogRepositoryProvider)
          .checkProductAvailability(
            commerceId: widget.commerce.id,
            productIds: checkedProductIds,
          );
      if (!mounted) return false;

      final checksById = <String, ProductAvailabilityCheck>{
        for (final check in checks) check.productId: check,
      };
      final nextLines = <CheckoutLine>[];
      final nextIssues = <String, String>{};

      for (final line in _lines) {
        final check = checksById[line.product.id];
        final currentProduct = check?.currentProduct;
        final resolvedProduct = currentProduct?.commerceId == widget.commerce.id
            ? currentProduct!
            : line.product;
        nextLines.add(
          CheckoutLine(product: resolvedProduct, quantity: line.quantity),
        );

        if (check == null || !check.isPurchasableFor(widget.commerce.id)) {
          nextIssues[line.product.id] = _availabilityIssueMessage(check);
        }
      }

      setState(() {
        _lines = nextLines;
        _availabilityIssues = nextIssues;
        _availabilityError = null;
        _hasVerifiedAvailability = true;
        _isCheckingAvailability = false;
        _fulfillmentType = _resolveCompatibleFulfillmentType(_fulfillmentType);
      });
      return nextIssues.isEmpty;
    } catch (error) {
      if (!mounted) return false;
      final message =
          error is CatalogException && error.message.trim().isNotEmpty
          ? error.message.trim()
          : 'No pudimos comprobar el catálogo. Revisa tu conexión e intenta nuevamente.';
      setState(() {
        _availabilityError = message;
        _hasVerifiedAvailability = false;
        _isCheckingAvailability = false;
      });
      if (showFailureDialog) {
        await showGenericErrorDialog(
          context,
          title: 'No pudimos verificar el carrito',
          details: message,
        );
      }
      return false;
    }
  }

  OrderFulfillmentType _resolveCompatibleFulfillmentType(
    OrderFulfillmentType current,
  ) {
    if (_supportsFulfillmentType(current)) return current;
    return _resolveInitialFulfillmentType();
  }

  String _availabilityIssueMessage(ProductAvailabilityCheck? check) {
    final product = check?.currentProduct;
    if (product == null || product.commerceId != widget.commerce.id) {
      return 'No disponible: ya no aparece en el catálogo de este comercio.';
    }
    if (product.availabilityStatus == ProductAvailabilityStatus.available) {
      return 'No está disponible para comprar en este momento.';
    }
    return '${product.availabilityStatus.label}: '
        '${product.availabilityStatus.customerDescription}';
  }

  void _removeUnavailableProduct(String productId) {
    if (_isSubmitting || _isCheckingAvailability) return;
    if (!_availabilityIssues.containsKey(productId)) return;

    setState(() {
      _lines = <CheckoutLine>[
        for (final line in _lines)
          if (line.product.id != productId) line,
      ];
      _availabilityIssues = <String, String>{
        for (final entry in _availabilityIssues.entries)
          if (entry.key != productId) entry.key: entry.value,
      };
      _availabilityError = null;
      _hasVerifiedAvailability = _lines.isNotEmpty;
      _fulfillmentType = _resolveCompatibleFulfillmentType(_fulfillmentType);
    });
    widget.onCartChanged?.call(List<CheckoutLine>.unmodifiable(_lines));
  }

  String _invalidProductsSummary() {
    final invalidProductIds = <String>[
      for (final line in _lines)
        if (_availabilityIssues.containsKey(line.product.id)) line.product.id,
    ];
    return _unavailableProductsGuidance(invalidProductIds);
  }

  String _unavailableProductsGuidance(Iterable<String> productIds) {
    final requestedIds = productIds.toSet();
    final matchingLines = requestedIds.isEmpty
        ? _lines
        : <CheckoutLine>[
            for (final line in _lines)
              if (requestedIds.contains(line.product.id)) line,
          ];
    final resolvedLines = matchingLines.isEmpty ? _lines : matchingLines;
    final names = <String>{
      for (final line in resolvedLines)
        if (line.product.name.trim().isNotEmpty) line.product.name.trim(),
    }.toList(growable: false);

    if (names.length == 1) {
      return '“${names.single}” ya no está disponible. Elimínalo del carrito o toca Actualizar disponibilidad antes de continuar.';
    }
    if (names.length > 1) {
      return 'Estos productos ya no están disponibles: ${names.join(', ')}. Elimínalos del carrito o toca Actualizar disponibilidad antes de continuar.';
    }
    return 'Uno o más productos ya no están disponibles. Actualiza el carrito y elimina los productos marcados antes de continuar.';
  }

  bool _isAvailabilityConflict(OrderCreationException error) {
    if (error.failure == OrderCreationFailure.unavailableProducts) return true;
    final message = error.message.toLowerCase();
    return message.contains('catalog items not available') ||
        message.contains('catalog items not found') ||
        message.contains('unavailable items');
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isCheckingAvailability) return;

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
        details:
            'No tenemos la información más reciente del pedido. Vuelve al detalle, actualízalo e intenta nuevamente.',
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
      final cartIsAvailable = await _revalidateAvailability(
        showFailureDialog: true,
      );
      if (!cartIsAvailable) {
        if (mounted && _availabilityIssues.isNotEmpty) {
          await showGenericErrorDialog(
            context,
            title: 'Hay productos no disponibles',
            details: _invalidProductsSummary(),
          );
        }
        return;
      }

      final items = <OrderItemInput>[
        for (final line in _lines)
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
      if (_isUpdatingOrder) {
        Navigator.of(context).pop(OrderCheckoutResult(creationResult: result));
        return;
      }

      final orderId = result.orderId?.trim();
      if (orderId == null || orderId.isEmpty) {
        await showGenericErrorDialog(
          context,
          title: 'No pudimos confirmar el pedido',
          details:
              'El pedido fue enviado, pero no recibimos su identificador. '
              'Revisa tus pedidos antes de volver a intentarlo.',
        );
        return;
      }

      final normalizedNotes = _notesController.text.trim();
      final normalizedStatus = result.status?.trim();
      Navigator.of(context).pop(
        OrderCheckoutResult(
          creationResult: result,
          confirmation: OrderConfirmationData(
            orderId: orderId,
            status: normalizedStatus == null || normalizedStatus.isEmpty
                ? 'CREATED'
                : normalizedStatus,
            items: <OrderConfirmationItem>[
              for (final line in _lines)
                OrderConfirmationItem(
                  name: line.product.name,
                  quantity: line.quantity,
                  lineTotal: line.lineTotal,
                ),
            ],
            totalAmount: result.totalAmount ?? _total,
            currency: _orderCurrency,
            fulfillmentType: _fulfillmentType,
            merchantName: widget.commerce.name,
            address: submittedLocation?.addressLabel ?? submittedAddress,
            notes: normalizedNotes.isEmpty ? null : normalizedNotes,
            estimatedDeliveryAt: result.estimatedDeliveryAt,
            estimatedDeliveryMinutes: _fulfillmentType.requiresAddress
                ? widget.commerce.deliveryMinutes
                : null,
          ),
        ),
      );
    } on OrderCreationException catch (error) {
      if (!mounted) return;

      final cartIsStillAvailable = await _revalidateAvailability();
      if (!mounted) return;
      if (!cartIsStillAvailable && _availabilityIssues.isNotEmpty) {
        await showGenericErrorDialog(
          context,
          title: 'Revisa tu carrito',
          details: _invalidProductsSummary(),
        );
        return;
      }

      if (_isAvailabilityConflict(error)) {
        await showGenericErrorDialog(
          context,
          title: 'Revisa tu carrito',
          details: _unavailableProductsGuidance(error.unavailableProductIds),
        );
        return;
      }

      await showGenericErrorDialog(
        context,
        title: _isUpdatingOrder
            ? 'Error al actualizar pedido'
            : 'No pudimos finalizar la compra',
        details: error.message,
      );
    } catch (_) {
      if (!mounted) return;
      await showGenericErrorDialog(
        context,
        title: _isUpdatingOrder
            ? 'Error al actualizar pedido'
            : 'No pudimos finalizar la compra',
        details: _isUpdatingOrder
            ? 'No se pudo actualizar el pedido. Intenta nuevamente.'
            : 'No se pudo enviar el pedido. Intenta nuevamente.',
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
      _CheckoutItemProfile.products => 'Se completa con tu ubicación actual',
      _CheckoutItemProfile.services => 'Se completa con tu ubicación actual',
      _CheckoutItemProfile.mixed => 'Se completa con tu ubicación actual',
    };
  }

  @override
  Widget build(BuildContext context) {
    final totalLabel = _isUpdatingOrder ? 'Ítems' : 'Total';
    final totalAmount = _isUpdatingOrder ? _subtotal : _total;
    final confirmLabel = _isUpdatingOrder
        ? 'Agregar al pedido'
        : 'Finalizar compra';
    final hasValidCart =
        _lines.isNotEmpty &&
        _hasVerifiedAvailability &&
        !_isCheckingAvailability &&
        _availabilityIssues.isEmpty;
    final canConfirm =
        hasValidCart &&
        (_isUpdatingOrder
            ? _canUpdateOrderVersion()
            : _hasCompatibleFulfillmentType);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isUpdatingOrder ? 'Agregar ítems' : 'Resumen del pedido'),
      ),
      body: AppGradientSurface(
        child: Form(
          key: _formKey,
          child: ListView(
            key: const ValueKey('checkout_form'),
            padding: appKeyboardAwareScrollPadding(context, AppInsets.listPage),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              _CommerceCard(commerce: widget.commerce),
              const SizedBox(height: 12),
              _CheckoutAvailabilityCard(
                isChecking: _isCheckingAvailability,
                hasVerifiedAvailability: _hasVerifiedAvailability,
                errorMessage: _availabilityError,
                unavailableCount: _availabilityIssues.length,
                enabled: !_isSubmitting,
                onRefresh: _revalidateAvailability,
              ),
              const SizedBox(height: 12),
              _CheckoutItemsCard(
                lines: _lines,
                showDeliveryFee: _shouldChargeDeliveryFee,
                availabilityIssues: _availabilityIssues,
                enabled: !_isSubmitting && !_isCheckingAvailability,
                onRemoveUnavailable: _removeUnavailableProduct,
              ),
              if (!_isUpdatingOrder) ...[
                const SizedBox(height: 12),
                _FulfillmentTypeCard(
                  selectedType: _fulfillmentType,
                  enabled: !_isSubmitting && !_isCheckingAvailability,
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
                          // Solo GPS: este campo no abre el teclado.
                          AppInputSurface(
                            child: TextFormField(
                              key: const ValueKey('checkout_address'),
                              controller: _addressController,
                              minLines: 1,
                              maxLines: 4,
                              decoration: InputDecoration(
                                labelText: 'Dirección',
                                hintText: _addressHint,
                                helperText: _deliveryLocation == null
                                    ? 'Usa el botón para seleccionar tu ubicación.'
                                    : 'Ubicación lista para usar.',
                              ),
                              validator: _validateAddress,
                              readOnly: true,
                              showCursor: false,
                              enabled: !_isSubmitting && !_isRequestingLocation,
                            ),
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
                              'Usaremos el punto seleccionado como destino.',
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
          child: _isSubmitting || _isCheckingAvailability
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                )
              : Text(
                  _lines.isEmpty
                      ? 'Carrito vacío'
                      : _availabilityIssues.isNotEmpty
                      ? 'Revisa el carrito'
                      : confirmLabel,
                ),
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
        deliveryLabel: 'Entrega a domicilio',
        pickupLabel: 'Retiro en local',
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
        deliveryLabel: 'Entrega a domicilio',
        pickupLabel: 'Retiro en local',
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
        deliveryLabel: 'Entrega a domicilio',
        pickupLabel: 'Retiro en local',
        deliveryTagline: 'Entrega + servicio en sitio',
        pickupTagline: 'Retiro + servicio en local',
        deliveryDescription:
            'Entregamos los productos y realizamos el servicio en tu dirección.',
        pickupDescription:
            'Retiras los productos y realizas el servicio en el local.',
        deliveryIcon: Icons.delivery_dining_rounded,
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
            AppFocusScrollField(
              child: TextFormField(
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
              '${commerce.category?.trim().isNotEmpty == true ? commerce.category!.trim() : 'General'} '
              '• ~${commerce.deliveryMinutes} min',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckoutAvailabilityCard extends StatelessWidget {
  const _CheckoutAvailabilityCard({
    required this.isChecking,
    required this.hasVerifiedAvailability,
    required this.errorMessage,
    required this.unavailableCount,
    required this.enabled,
    required this.onRefresh,
  });

  final bool isChecking;
  final bool hasVerifiedAvailability;
  final String? errorMessage;
  final int unavailableCount;
  final bool enabled;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError = errorMessage?.trim().isNotEmpty ?? false;
    final hasUnavailable = unavailableCount > 0;
    final color = hasError || hasUnavailable
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    final title = isChecking
        ? 'Comprobando disponibilidad'
        : hasError
        ? 'No pudimos verificar el carrito'
        : hasUnavailable
        ? 'Revisa tu carrito'
        : hasVerifiedAvailability
        ? 'Disponibilidad verificada'
        : 'Verifica tu carrito';
    final description = isChecking
        ? 'Estamos consultando el estado y el precio actual de cada producto.'
        : hasError
        ? errorMessage!.trim()
        : hasUnavailable
        ? unavailableCount == 1
              ? 'Un producto dejó de estar disponible. Elimínalo o vuelve a comprobarlo.'
              : '$unavailableCount productos dejaron de estar disponibles. Elimínalos o vuelve a comprobarlos.'
        : hasVerifiedAvailability
        ? 'Los productos y precios están actualizados.'
        : 'Comprueba nuevamente el catálogo antes de confirmar.';

    return Card(
      key: const ValueKey('checkout_availability_card'),
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 32,
              child: isChecking
                  ? Padding(
                      padding: const EdgeInsets.all(7),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  : Icon(
                      hasError || hasUnavailable
                          ? Icons.error_outline_rounded
                          : Icons.verified_outlined,
                      color: color,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(description, style: theme.textTheme.bodySmall),
                  if (!isChecking) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      key: const ValueKey('checkout_refresh_availability'),
                      onPressed: enabled ? onRefresh : null,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Actualizar disponibilidad'),
                    ),
                  ],
                ],
              ),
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
    required this.availabilityIssues,
    required this.enabled,
    required this.onRemoveUnavailable,
  });

  static const double _deliveryFee = 7000;

  final List<CheckoutLine> lines;
  final bool showDeliveryFee;
  final Map<String, String> availabilityIssues;
  final bool enabled;
  final ValueChanged<String> onRemoveUnavailable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = lines
        .where((line) => !availabilityIssues.containsKey(line.product.id))
        .fold<double>(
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
              Container(
                key: ValueKey('checkout_line_${line.product.id}'),
                margin: const EdgeInsets.only(bottom: 8),
                padding: availabilityIssues.containsKey(line.product.id)
                    ? const EdgeInsets.all(10)
                    : EdgeInsets.zero,
                decoration: availabilityIssues.containsKey(line.product.id)
                    ? BoxDecoration(
                        color: theme.colorScheme.errorContainer.withValues(
                          alpha: 0.42,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      )
                    : null,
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
                        color: availabilityIssues.containsKey(line.product.id)
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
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
                          if (availabilityIssues[line.product.id]
                              case final issue?) ...[
                            const SizedBox(height: 4),
                            Text(
                              issue,
                              key: ValueKey(
                                'checkout_unavailable_${line.product.id}',
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextButton.icon(
                              key: ValueKey(
                                'checkout_remove_unavailable_${line.product.id}',
                              ),
                              onPressed: enabled
                                  ? () => onRemoveUnavailable(line.product.id)
                                  : null,
                              style: TextButton.styleFrom(
                                foregroundColor: theme.colorScheme.error,
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(44, 44),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(
                                Icons.remove_shopping_cart_outlined,
                                size: 17,
                              ),
                              label: const Text('Eliminar del carrito'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!availabilityIssues.containsKey(line.product.id))
                      Text(
                        CurrencyFormatter.formatGuarani(line.lineTotal),
                        style: theme.textTheme.titleSmall,
                      ),
                  ],
                ),
              ),
            if (lines.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Tu carrito quedó vacío. Regresa al catálogo para agregar productos.',
                  key: const ValueKey('checkout_empty_cart'),
                  style: theme.textTheme.bodyMedium,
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
