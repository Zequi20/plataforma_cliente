import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/device_location_service.dart';
import '../../../../core/utils/phone_number.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/entities/product.dart';
import '../../../catalog/domain/repositories/catalog_repository.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../catalog/presentation/viewmodels/catalog_viewmodel.dart';
import '../../application/order_submission_service.dart';
import '../../data/order_payloads.dart';
import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/order_amounts.dart';
import '../../domain/entities/order_creation_attempt.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_drafts.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';
import '../models/order_checkout_result.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';
import '../widgets/pending_order_attempt.dart';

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

/// A cart with services and products is never ordered: services go on their
/// own, without a courier.
enum _CheckoutItemProfile {
  products,
  services,
  mixed;

  bool get isServiceOnly => this == _CheckoutItemProfile.services;
  bool get hasServices => this != _CheckoutItemProfile.products;
}

/// Where a service is performed. Either way the order is PICKUP: the merchant
/// sends the professional or receives the customer, and arranges it by phone.
enum _ServicePlace { customerAddress, merchant }

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _referenceController = TextEditingController();
  final TextEditingController _cashController = TextEditingController();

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
  String _serviceTimePreference = 'Lo antes posible';

  /// Customer's choice when every service can be performed in both places.
  _ServicePlace _servicePlace = _ServicePlace.merchant;

  /// Server amounts shown to the customer. Confirming accepts exactly these.
  CatalogQuote? _quote;
  bool _isQuoting = false;
  OrderCreationException? _quoteError;
  int _quoteSequence = 0;

  OrderPaymentMethod? _paymentMethod;
  String? _cashError;

  /// Unresolved creation attempt of this account (H03).
  OrderCreationAttempt? _pendingAttempt;
  bool _isResolvingAttempt = false;

  /// Current order when adding items to it.
  OrderDetail? _orderToUpdate;
  String? _orderToUpdateError;

  /// New total returned by the API in an items conflict, to accept again.
  num? _acceptedAdditionTotal;

  bool get _isUpdatingOrder =>
      (widget.orderIdToUpdate?.trim().isNotEmpty ?? false);

  _CheckoutItemProfile get _itemProfile {
    final hasProducts = _lines.any((line) => line.product.type.isProduct);
    final hasServices = _lines.any((line) => line.product.type.isService);
    if (hasProducts && hasServices) return _CheckoutItemProfile.mixed;
    if (hasServices) return _CheckoutItemProfile.services;
    return _CheckoutItemProfile.products;
  }

  bool get _supportsDeliveryFulfillment =>
      _supportsFulfillmentType(OrderFulfillmentType.delivery);

  bool get _supportsPickupFulfillment =>
      _supportsFulfillmentType(OrderFulfillmentType.pickup);

  bool get _hasCompatibleFulfillmentType =>
      _supportsDeliveryFulfillment || _supportsPickupFulfillment;

  Iterable<CheckoutLine> get _serviceLines =>
      _lines.where((line) => line.product.type.isService);

  bool get _canServeAtCustomerAddress =>
      _serviceLines.every((line) => line.product.serviceMode.supportsDelivery);

  bool get _canServeAtMerchant =>
      _serviceLines.every((line) => line.product.serviceMode.supportsLocal);

  /// Null when the services are performed in different places.
  _ServicePlace? get _effectiveServicePlace {
    if (_canServeAtCustomerAddress && _canServeAtMerchant) return _servicePlace;
    if (_canServeAtCustomerAddress) return _ServicePlace.customerAddress;
    if (_canServeAtMerchant) return _ServicePlace.merchant;
    return null;
  }

  /// The professional needs the address when any service is performed there.
  bool get _needsServiceAddress =>
      _itemProfile.isServiceOnly &&
      _effectiveServicePlace != _ServicePlace.merchant;

  bool get _collectsAddress =>
      _fulfillmentType.requiresAddress || _needsServiceAddress;

  String get _orderCurrency {
    final quoteCurrency = _quote?.currency;
    if (quoteCurrency != null) return quoteCurrency;
    if (_lines.isEmpty) return 'PYG';
    final normalized = _lines.first.product.currency.trim().toUpperCase();
    return normalized.isEmpty ? 'PYG' : normalized;
  }

  /// Fulfillment the quote is requested for. An addition keeps the order's.
  OrderFulfillmentType get _effectiveFulfillmentType => _isUpdatingOrder
      ? (_orderToUpdate?.fulfillmentType ?? _fulfillmentType)
      : _fulfillmentType;

  /// Total the customer accepts with the confirm button. Null while unknown.
  num? get _displayedTotal {
    final quote = _quote;
    if (quote == null) return null;
    if (!_isUpdatingOrder) return quote.total;
    return _acceptedAdditionTotal ?? _computedAdditionTotal;
  }

  num? get _computedAdditionTotal {
    final quote = _quote;
    final current = _orderToUpdate?.totalAmount;
    if (quote == null || current == null) return null;
    return current + quote.subtotal;
  }

  /// Declared cash of the order being updated no longer covers the new total.
  bool get _additionNeedsNewCash {
    final order = _orderToUpdate;
    final total = _displayedTotal;
    if (order == null || total == null) return false;
    final cash = order.cashAmount;
    return order.paymentMethod == OrderPaymentMethod.cash &&
        cash != null &&
        cash < total;
  }

  @override
  void initState() {
    super.initState();
    _lines = List<CheckoutLine>.of(widget.lines);
    _fulfillmentType = _resolveInitialFulfillmentType();
    _phoneController.text = normalizePhoneNumber(
      ref.read(authViewModelProvider).user?.phone ?? '',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      unawaited(_loadPendingAttempt());
      if (_isUpdatingOrder) await _loadOrderToUpdate();
      _autoCaptureLocationOnLoad();
      await _revalidateAvailability();
    });
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    _phoneController.dispose();
    _referenceController.dispose();
    _cashController.dispose();
    super.dispose();
  }

  String? get _accountId => ref.read(currentOrderAccountIdProvider);

  Future<void> _loadPendingAttempt() async {
    final accountId = _accountId;
    if (accountId == null || _isUpdatingOrder) return;
    final attempt = await ref
        .read(orderSubmissionServiceProvider)
        .pendingAttempt(accountId);
    if (!mounted) return;
    setState(() => _pendingAttempt = attempt);
  }

  Future<void> _loadOrderToUpdate() async {
    final orderId = widget.orderIdToUpdate?.trim();
    if (orderId == null || orderId.isEmpty) return;
    try {
      final order = await ref
          .read(ordersRepositoryProvider)
          .getOrderDetail(orderId: orderId);
      if (!mounted) return;
      setState(() {
        _orderToUpdate = order;
        _orderToUpdateError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _orderToUpdateError =
            'No pudimos leer el pedido actual. Vuelve al detalle e intenta nuevamente.';
      });
    }
  }

  /// Every line counts (H05). A service is always PICKUP: its mode only says
  /// where it is performed, and the merchant arranges it by phone.
  bool _supportsFulfillmentType(OrderFulfillmentType type) {
    if (_itemProfile == _CheckoutItemProfile.mixed) return false;
    for (final line in _lines) {
      final mode = line.product.serviceMode;
      if (mode == ServiceMode.invalid) return false;
      final supportsMode = line.product.type.isService
          ? type == OrderFulfillmentType.pickup
          : switch (type) {
              OrderFulfillmentType.delivery => mode.supportsDelivery,
              OrderFulfillmentType.pickup => mode.supportsLocal,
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
    if (_lines.any((line) => line.product.serviceMode == ServiceMode.invalid)) {
      return 'Un ítem tiene una modalidad que el comercio debe corregir. '
          'Quítalo del carrito para continuar.';
    }
    if (_itemProfile == _CheckoutItemProfile.mixed) return _mixedCartMessage;
    if (_itemProfile.hasServices) return null;
    if (_supportsDeliveryFulfillment && _supportsPickupFulfillment) return null;
    if (_supportsDeliveryFulfillment) {
      return 'Algunos ítems solo están disponibles con entrega a domicilio.';
    }
    if (_supportsPickupFulfillment) {
      return 'Algunos ítems solo están disponibles con retiro en local.';
    }
    return 'Tu carrito combina ítems solo a domicilio y solo con retiro en '
        'local. Haz un pedido por cada modalidad.';
  }

  static const _mixedCartMessage =
      'Los servicios se piden por separado. Quita los productos o los '
      'servicios del carrito para continuar.';

  /// An order never mixes services and products; the API rejects it too.
  String? get _additionRestrictionMessage {
    final order = _orderToUpdate;
    if (order == null) return null;
    if (_itemProfile == _CheckoutItemProfile.mixed) return _mixedCartMessage;
    final orderHasServices = order.items.any((item) => item.isService);
    final orderHasProducts = order.items.any(
      (item) => item.itemType == 'PRODUCT',
    );
    if (_itemProfile.hasServices &&
        (orderHasProducts ||
            order.fulfillmentType == OrderFulfillmentType.delivery)) {
      return 'Los servicios se piden por separado. Haz un pedido aparte para '
          'el servicio.';
    }
    if (!_itemProfile.hasServices && orderHasServices) {
      return 'Este pedido es de servicios. Haz un pedido aparte para los '
          'productos.';
    }
    return null;
  }

  String? _validateAddress(String? value) {
    if (!_collectsAddress) {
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

  String? _validatePhone(String? value) {
    final phone = value?.trim() ?? '';
    // The merchant arranges every service by phone.
    if (phone.isEmpty && _itemProfile.isServiceOnly) {
      return 'Ingresa un teléfono para coordinar el servicio.';
    }
    if (phone.isEmpty) return null;
    if (phone.length < 6 || phone.length > 30) {
      return 'Ingresa un teléfono válido.';
    }
    return null;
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
    unawaited(_refreshQuote());
  }

  /// Only says where the service is performed; the order stays PICKUP.
  void _selectServicePlace(_ServicePlace place) {
    if (_isSubmitting || _servicePlace == place) return;
    setState(() {
      _servicePlace = place;
      if (!_collectsAddress) {
        _addressController.clear();
        _deliveryLocation = null;
      }
    });
  }

  Future<void> _autoCaptureLocationOnLoad() async {
    if (!mounted || _didAutoCaptureLocation) return;
    if (_isUpdatingOrder || !_collectsAddress) return;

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
    if (!_collectsAddress) {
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
    if (!_collectsAddress) {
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
          _quote = null;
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
      if (nextIssues.isEmpty) await _refreshQuote();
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

  List<OrderItemInput> get _quoteItems => <OrderItemInput>[
    for (final line in _lines)
      if (!_availabilityIssues.containsKey(line.product.id))
        // The catalog price only helps offline fakes; the API ignores it in
        // quotes and always prices from the catalog.
        OrderItemInput(
          productId: line.product.id,
          quantity: line.quantity,
          unitPrice: line.product.price,
        ),
  ];

  /// Asks the API for the current amounts. Returns the fresh quote, or null
  /// when it could not be obtained (the reason is kept in [_quoteError]).
  Future<CatalogQuote?> _refreshQuote() async {
    final items = _quoteItems;
    if (items.isEmpty ||
        (!_isUpdatingOrder && !_hasCompatibleFulfillmentType)) {
      if (mounted) setState(() => _quote = null);
      return null;
    }
    final sequence = ++_quoteSequence;
    setState(() {
      _isQuoting = true;
      _quoteError = null;
    });
    try {
      final quote = await ref
          .read(ordersRepositoryProvider)
          .quoteCatalogOrder(
            merchantId: widget.commerce.id,
            fulfillmentType: _effectiveFulfillmentType,
            items: items,
          );
      if (!mounted || sequence != _quoteSequence) return null;
      setState(() {
        _isQuoting = false;
        _quote = quote;
        _quoteError = null;
      });
      return quote;
    } on OrderCreationException catch (error) {
      if (!mounted || sequence != _quoteSequence) return null;
      setState(() {
        _isQuoting = false;
        _quote = null;
        _quoteError = error;
      });
      return null;
    } catch (_) {
      if (!mounted || sequence != _quoteSequence) return null;
      setState(() {
        _isQuoting = false;
        _quote = null;
        _quoteError = const OrderCreationException(
          'No pudimos calcular el total. Intenta nuevamente.',
          failure: OrderCreationFailure.network,
        );
      });
      return null;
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
    unawaited(_refreshQuote());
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

  /// Validates the declared cash against the accepted total. Null cash means
  /// the customer did not declare an amount (no change information).
  num? _readCashAmount({required num total, required bool required}) {
    final raw = _cashController.text.trim().replaceAll(RegExp(r'[.\s]'), '');
    if (raw.isEmpty) {
      if (required) {
        setState(
          () => _cashError =
              'Indica con cuánto vas a pagar: el total ahora es '
              '${CurrencyFormatter.format(total, _orderCurrency)}.',
        );
        throw const _CheckoutValidationException();
      }
      setState(() => _cashError = null);
      return null;
    }
    final amount = num.tryParse(raw.replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      setState(() => _cashError = 'Ingresa un monto válido.');
      throw const _CheckoutValidationException();
    }
    if (amount < total) {
      setState(
        () => _cashError =
            'El monto tiene que cubrir el total de '
            '${CurrencyFormatter.format(total, _orderCurrency)}.',
      );
      throw const _CheckoutValidationException();
    }
    setState(() => _cashError = null);
    return amount;
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isCheckingAvailability || _isQuoting) return;

    if (!_isUpdatingOrder && !_hasCompatibleFulfillmentType) {
      await showGenericErrorDialog(
        context,
        title: 'Modalidad no disponible',
        details:
            _fulfillmentRestrictionMessage ??
            'Los ítems seleccionados no comparten una modalidad en común. '
                'Separa tu pedido y vuelve a intentar.',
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

    final acceptedQuote = _quote;
    if (acceptedQuote == null) {
      await _showQuoteProblem();
      return;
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
      if (!mounted) return;

      // Revalidation refreshed the quote. Different amounts are not accepted
      // silently: show them and wait for another confirmation (H04).
      final currentQuote = _quote;
      if (currentQuote == null) {
        await _showQuoteProblem();
        return;
      }
      if (!currentQuote.hasSameAmountsAs(acceptedQuote)) {
        _acceptedAdditionTotal = null;
        await _showAmountsChangedDialog();
        return;
      }

      if (_isUpdatingOrder) {
        await _submitAddition(currentQuote);
      } else {
        await _submitCreation(currentQuote);
      }
    } on _CheckoutValidationException {
      // The field shows the reason.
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

  Future<void> _submitCreation(CatalogQuote quote) async {
    final accountId = _accountId;
    if (accountId == null) {
      await showGenericErrorDialog(
        context,
        title: 'Inicia sesión',
        details: 'Necesitas una sesión activa para enviar el pedido.',
      );
      return;
    }
    final paymentMethod = _paymentMethod;
    if (paymentMethod == null) {
      await showGenericErrorDialog(
        context,
        title: 'Elige cómo vas a pagar',
        details: 'Selecciona efectivo o transferencia para continuar.',
      );
      return;
    }
    final cashAmount = paymentMethod == OrderPaymentMethod.cash
        ? _readCashAmount(total: quote.total, required: false)
        : null;
    final submittedAddress = _resolveSubmittedAddress();
    final payload = buildCatalogOrderPayload(
      CatalogOrderDraft(
        merchantId: widget.commerce.id,
        quote: quote,
        address: submittedAddress,
        deliveryLocation: _resolveSubmittedLocation(submittedAddress),
        addressReference: _referenceController.text,
        contactPhone: _phoneController.text,
        payment: OrderPaymentSelection(
          method: paymentMethod,
          cashAmount: cashAmount,
        ),
        notes: _serviceNotes,
        serviceAtCustomerAddress: _needsServiceAddress,
      ),
    );

    final outcome = await ref
        .read(orderSubmissionServiceProvider)
        .submit(
          accountId: accountId,
          kind: OrderCreationKind.catalog,
          payload: payload,
          summary: OrderAttemptSummary(
            title: widget.commerce.name,
            merchantId: widget.commerce.id,
            totalAmount: quote.total,
            currency: quote.currency,
          ),
        );
    if (!mounted) return;
    await _handleCreationOutcome(outcome, quote: quote);
  }

  String? get _serviceNotes {
    final notes = _notesController.text.trim();
    if (!_itemProfile.hasServices) return notes.isEmpty ? null : notes;
    final preference = 'Preferencia horaria: $_serviceTimePreference.';
    if (notes.isEmpty) return preference;
    return '$preference $notes';
  }

  Future<void> _handleCreationOutcome(
    OrderSubmissionOutcome outcome, {
    CatalogQuote? quote,
  }) async {
    switch (outcome) {
      case OrderSubmissionCreated(:final result):
        setState(() => _pendingAttempt = null);
        ref.invalidate(ordersHistoryViewModelProvider);
        _popWithCreatedOrder(result, quote);
      case OrderSubmissionRejected(:final error):
        await _handleRejectedCreation(error);
      case OrderSubmissionUncertain() ||
          OrderSubmissionBlocked() ||
          OrderSubmissionExpired():
        final pending = switch (outcome) {
          OrderSubmissionUncertain(:final attempt) => attempt,
          OrderSubmissionBlocked(:final pending) => pending,
          OrderSubmissionExpired(:final attempt) => attempt,
          _ => null,
        };
        setState(() => _pendingAttempt = pending);
        await showSubmissionOutcomeDialog(context, outcome);
    }
  }

  Future<void> _handleRejectedCreation(OrderCreationException error) async {
    switch (error.failure) {
      case OrderCreationFailure.amountsChanged:
        final quote = error.quote;
        if (quote != null) {
          setState(() => _quote = quote);
        } else {
          await _refreshQuote();
        }
        if (!mounted) return;
        await _showAmountsChangedDialog();
      case OrderCreationFailure.unavailableProducts:
        await _revalidateAvailability();
        if (!mounted) return;
        await showGenericErrorDialog(
          context,
          title: 'Revisa tu carrito',
          details: _availabilityIssues.isNotEmpty
              ? _invalidProductsSummary()
              : _unavailableProductsGuidance(error.unavailableProductIds),
        );
      case OrderCreationFailure.cashAmountTooLow:
        setState(() => _cashError = error.message);
      default:
        await _refreshQuote();
        if (!mounted) return;
        await showGenericErrorDialog(
          context,
          title: _rejectionTitle(error.failure),
          details: error.message,
        );
    }
  }

  String _rejectionTitle(OrderCreationFailure failure) => switch (failure) {
    OrderCreationFailure.merchantClosed => 'El comercio está cerrado',
    OrderCreationFailure.merchantUnavailable => 'Comercio no disponible',
    OrderCreationFailure.fulfillmentNotAllowed ||
    OrderCreationFailure.invalidFulfillmentMode => 'Modalidad no disponible',
    OrderCreationFailure.currencyNotSupported => 'Moneda no admitida',
    _ =>
      _isUpdatingOrder
          ? 'Error al actualizar pedido'
          : 'No pudimos finalizar la compra',
  };

  Future<void> _showAmountsChangedDialog() {
    final total = _displayedTotal;
    return showGenericErrorDialog(
      context,
      title: 'Los importes cambiaron',
      details: total == null
          ? 'Revisa el detalle actualizado antes de confirmar.'
          : 'El nuevo total es ${CurrencyFormatter.format(total, _orderCurrency)}. '
                'Revisa el detalle y vuelve a confirmar para aceptarlo.',
      acceptLabel: 'Revisar',
    );
  }

  Future<void> _showQuoteProblem() {
    final error = _quoteError;
    return showGenericErrorDialog(
      context,
      title: error == null
          ? 'Calculando el total'
          : _rejectionTitle(error.failure),
      details:
          error?.message ??
          'Espera a que se calcule el total antes de confirmar.',
    );
  }

  Future<void> _submitAddition(CatalogQuote quote) async {
    final order = _orderToUpdate;
    final total = _displayedTotal;
    if (order == null || total == null || order.version == null) {
      await showGenericErrorDialog(
        context,
        title: 'Error al actualizar pedido',
        details:
            _orderToUpdateError ??
            'No pudimos leer el pedido actual. Vuelve al detalle e intenta nuevamente.',
      );
      return;
    }
    final payment = _additionNeedsNewCash
        ? OrderPaymentSelection(
            method: OrderPaymentMethod.cash,
            cashAmount: _readCashAmount(total: total, required: true),
          )
        : null;
    try {
      final result = await ref
          .read(ordersRepositoryProvider)
          .addItemsToOrder(
            orderId: order.id,
            expectedVersion: order.version!,
            items: <OrderItemInput>[
              for (final line in quote.lines)
                OrderItemInput(
                  productId: line.productId,
                  quantity: line.quantity,
                  unitPrice: line.unitPrice,
                ),
            ],
            acceptedTotal: total,
            acceptedCurrency: quote.currency,
            payment: payment,
          );
      if (!mounted) return;
      Navigator.of(context).pop(OrderCheckoutResult(creationResult: result));
    } on OrderCreationException catch (error) {
      if (!mounted) return;
      switch (error.failure) {
        case OrderCreationFailure.amountsChanged:
          final preview = error.preview;
          setState(() => _acceptedAdditionTotal = preview?.newTotal);
          if (preview == null) await _refreshQuote();
          if (!mounted) return;
          await _showAmountsChangedDialog();
        case OrderCreationFailure.cashAmountTooLow:
          await _loadOrderToUpdate();
          final requiredTotal = error.requiredTotal ?? total;
          setState(
            () => _cashError =
                'El monto tiene que cubrir el total de '
                '${CurrencyFormatter.format(requiredTotal, _orderCurrency)}.',
          );
        case OrderCreationFailure.versionConflict:
          await _loadOrderToUpdate();
          if (!mounted) return;
          await showGenericErrorDialog(
            context,
            title: 'El pedido cambió',
            details:
                'Actualizamos el pedido. Revisa el nuevo total y vuelve a confirmar.',
          );
        default:
          await showGenericErrorDialog(
            context,
            title: _rejectionTitle(error.failure),
            details: error.message,
          );
      }
    }
  }

  void _popWithCreatedOrder(OrderCreationResult result, CatalogQuote? quote) {
    final orderId = result.orderId?.trim();
    if (orderId == null || orderId.isEmpty) return;
    final createdOrder = result.order;
    final normalizedNotes = _notesController.text.trim();
    final normalizedStatus = result.status?.trim();
    final submittedAddress = _resolveSubmittedAddress();
    Navigator.of(context).pop(
      OrderCheckoutResult(
        creationResult: result,
        confirmation: OrderConfirmationData(
          orderId: orderId,
          status: normalizedStatus == null || normalizedStatus.isEmpty
              ? 'CREATED'
              : normalizedStatus,
          items: createdOrder != null && createdOrder.items.isNotEmpty
              ? <OrderConfirmationItem>[
                  for (final item in createdOrder.items)
                    OrderConfirmationItem(
                      name: _lineName(item.productId, item.productName),
                      quantity: item.quantity,
                      lineTotal:
                          item.lineTotal ??
                          (item.unitPrice ?? 0) * item.quantity,
                    ),
                ]
              : <OrderConfirmationItem>[
                  for (final line in quote?.lines ?? const <CatalogQuoteLine>[])
                    OrderConfirmationItem(
                      name: _lineName(line.productId, line.name),
                      quantity: line.quantity,
                      lineTotal: line.lineTotal.toDouble(),
                    ),
                ],
          totalAmount: (result.totalAmount ?? quote?.total ?? 0).toDouble(),
          currency: result.currency ?? quote?.currency ?? _orderCurrency,
          fulfillmentType: _fulfillmentType,
          merchantName: widget.commerce.name,
          address:
              createdOrder?.address ??
              _resolveSubmittedLocation(submittedAddress)?.addressLabel ??
              submittedAddress,
          notes: normalizedNotes.isEmpty ? null : normalizedNotes,
          estimatedDeliveryAt: result.estimatedDeliveryAt,
          subtotal: createdOrder?.subtotal ?? quote?.subtotal.toDouble(),
          deliveryFee:
              createdOrder?.deliveryFee ?? quote?.deliveryFee.toDouble(),
          paymentMethod: createdOrder?.paymentMethod ?? _paymentMethod,
          cashAmount: createdOrder?.cashAmount,
          changeDue: createdOrder?.changeDue,
          contactPhone: createdOrder?.contactPhone,
          addressReference: createdOrder?.addressReference,
          isServiceOrder: _itemProfile.isServiceOnly,
        ),
      ),
    );
  }

  String _lineName(String productId, String fallback) {
    for (final line in _lines) {
      if (line.product.id == productId) return line.product.name;
    }
    return fallback;
  }

  /// Resends the pending attempt as it is (same key, same body).
  Future<void> _verifyPendingAttempt() async {
    if (_isResolvingAttempt) return;
    setState(() => _isResolvingAttempt = true);
    try {
      final remaining = await verifyPendingOrderAttempt(context, ref);
      if (mounted) setState(() => _pendingAttempt = remaining);
    } finally {
      if (mounted) setState(() => _isResolvingAttempt = false);
    }
  }

  Future<void> _reviewPendingAttempt() async {
    final attempt = _pendingAttempt;
    if (attempt == null || _isResolvingAttempt) return;
    setState(() => _isResolvingAttempt = true);
    try {
      final discarded = await reviewPendingOrderAttempt(context, ref, attempt);
      if (discarded && mounted) setState(() => _pendingAttempt = null);
    } finally {
      if (mounted) setState(() => _isResolvingAttempt = false);
    }
  }

  bool _canUpdateOrderVersion() {
    final orderId = widget.orderIdToUpdate?.trim();
    if (orderId == null || orderId.isEmpty) return false;
    return widget.orderVersionToUpdate != null && _orderToUpdate != null;
  }

  String get _addressTitle {
    return switch (_itemProfile) {
      _CheckoutItemProfile.products => 'Dirección de entrega',
      _CheckoutItemProfile.services => 'Dirección del servicio',
      _CheckoutItemProfile.mixed => 'Dirección de entrega y servicio',
    };
  }

  String get _addressHint => 'Se completa con tu ubicación actual';

  @override
  Widget build(BuildContext context) {
    final totalLabel = _isUpdatingOrder ? 'Nuevo total' : 'Total';
    final totalAmount = _displayedTotal;
    final confirmLabel = _isUpdatingOrder
        ? 'Agregar al pedido'
        : 'Finalizar compra';
    final hasValidCart =
        _lines.isNotEmpty &&
        _hasVerifiedAvailability &&
        !_isCheckingAvailability &&
        _availabilityIssues.isEmpty;
    final blockedByAttempt = !_isUpdatingOrder && _pendingAttempt != null;
    final canConfirm =
        hasValidCart &&
        _quote != null &&
        !_isQuoting &&
        !blockedByAttempt &&
        (_isUpdatingOrder
            ? _canUpdateOrderVersion() && _additionRestrictionMessage == null
            : _hasCompatibleFulfillmentType);
    final busy = _isSubmitting || _isCheckingAvailability || _isQuoting;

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
              if (blockedByAttempt) ...[
                PendingOrderAttemptCard(
                  attempt: _pendingAttempt!,
                  isBusy: _isResolvingAttempt,
                  onVerify: _verifyPendingAttempt,
                  onReview: _reviewPendingAttempt,
                ),
                const SizedBox(height: 12),
              ],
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
              if (_quoteError != null && !_isQuoting) ...[
                const SizedBox(height: 12),
                _QuoteProblemCard(
                  error: _quoteError!,
                  onRetry: _isSubmitting ? null : _refreshQuote,
                ),
              ],
              const SizedBox(height: 12),
              _CheckoutItemsCard(
                lines: _lines,
                quote: _quote,
                isQuoting: _isQuoting,
                isUpdatingOrder: _isUpdatingOrder,
                currentOrderTotal: _orderToUpdate?.totalAmount,
                newOrderTotal: _isUpdatingOrder ? _displayedTotal : null,
                currency: _orderCurrency,
                availabilityIssues: _availabilityIssues,
                enabled: !_isSubmitting && !_isCheckingAvailability,
                onRemoveUnavailable: _removeUnavailableProduct,
                isServiceOrder: _itemProfile.isServiceOnly,
              ),
              if (_isUpdatingOrder) ...[
                const SizedBox(height: 12),
                _FixedFulfillmentCard(
                  order: _orderToUpdate,
                  errorMessage:
                      _orderToUpdateError ?? _additionRestrictionMessage,
                ),
                if (_additionNeedsNewCash) ...[
                  const SizedBox(height: 12),
                  _CashUpdateCard(
                    controller: _cashController,
                    errorText: _cashError,
                    declaredCash: _orderToUpdate?.cashAmount,
                    total: _displayedTotal,
                    currency: _orderCurrency,
                    enabled: !_isSubmitting,
                  ),
                ],
              ],
              if (!_isUpdatingOrder) ...[
                const SizedBox(height: 12),
                if (_itemProfile == _CheckoutItemProfile.mixed)
                  const _SeparateServicesCard(message: _mixedCartMessage)
                else if (_itemProfile.isServiceOnly)
                  _ServicePlaceCard(
                    place: _effectiveServicePlace,
                    canChoose:
                        _canServeAtCustomerAddress && _canServeAtMerchant,
                    enabled: !busy,
                    restrictionMessage: _fulfillmentRestrictionMessage,
                    onChanged: _selectServicePlace,
                  )
                else
                  _FulfillmentTypeCard(
                    selectedType: _fulfillmentType,
                    enabled: !busy,
                    allowsDelivery: _supportsDeliveryFulfillment,
                    allowsPickup: _supportsPickupFulfillment,
                    restrictionMessage: _fulfillmentRestrictionMessage,
                    onChanged: _selectFulfillmentType,
                  ),
                if (_collectsAddress) ...[
                  const SizedBox(height: 12),
                  _AddressCard(
                    title: _addressTitle,
                    hint: _addressHint,
                    controller: _addressController,
                    referenceController: _referenceController,
                    hasLocation: _deliveryLocation != null,
                    isRequestingLocation: _isRequestingLocation,
                    enabled: !_isSubmitting,
                    validator: _validateAddress,
                    onCaptureLocation: _captureCurrentLocation,
                    onClearLocation: _clearCapturedLocation,
                  ),
                ],
                if (_itemProfile.isServiceOnly) ...[
                  const SizedBox(height: 12),
                  _ServiceTimePreferenceCard(
                    value: _serviceTimePreference,
                    enabled: !_isSubmitting,
                    onChanged: (value) =>
                        setState(() => _serviceTimePreference = value),
                  ),
                ],
                const SizedBox(height: 12),
                _ContactCard(
                  controller: _phoneController,
                  enabled: !_isSubmitting,
                  validator: _validatePhone,
                  isServiceOrder: _itemProfile.isServiceOnly,
                ),
                const SizedBox(height: 12),
                _PaymentCard(
                  method: _paymentMethod,
                  cashController: _cashController,
                  cashError: _cashError,
                  total: _quote?.total,
                  currency: _orderCurrency,
                  enabled: !_isSubmitting,
                  onMethodChanged: (method) => setState(() {
                    _paymentMethod = method;
                    _cashError = null;
                  }),
                  onCashChanged: () => setState(() => _cashError = null),
                ),
                const SizedBox(height: 12),
                _CheckoutNotesCard(
                  controller: _notesController,
                  enabled: !_isSubmitting,
                  fulfillmentType: _fulfillmentType,
                  isServiceOrder: _itemProfile.isServiceOnly,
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
              totalAmount == null
                  ? (_isQuoting ? 'Calculando…' : '—')
                  : CurrencyFormatter.format(totalAmount, _orderCurrency),
              key: const ValueKey('checkout_total_amount'),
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
          child: busy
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
                      : blockedByAttempt
                      ? 'Verifica el pedido anterior'
                      : confirmLabel,
                ),
        ),
      ),
    );
  }
}

class _CheckoutValidationException implements Exception {
  const _CheckoutValidationException();
}

class _FulfillmentTypeCard extends StatelessWidget {
  const _FulfillmentTypeCard({
    required this.selectedType,
    required this.enabled,
    required this.allowsDelivery,
    required this.allowsPickup,
    required this.restrictionMessage,
    required this.onChanged,
  });

  final OrderFulfillmentType selectedType;
  final bool enabled;
  final bool allowsDelivery;
  final bool allowsPickup;
  final String? restrictionMessage;
  final ValueChanged<OrderFulfillmentType> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDelivery = selectedType == OrderFulfillmentType.delivery;
    final description = isDelivery
        ? 'Te llevamos el pedido a la dirección que indiques.'
        : 'Retiras tu pedido directamente en el local.';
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
              'Modalidad de pedido',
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
                    icon: Icons.delivery_dining_rounded,
                    title: 'Entrega a domicilio',
                    subtitle: allowsDelivery
                        ? 'Te lo llevamos'
                        : 'No disponible para estos productos',
                    onTap: () => onChanged(OrderFulfillmentType.delivery),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _FulfillmentOptionCard(
                    key: const ValueKey('checkout_fulfillment_pickup'),
                    selected: !isDelivery,
                    enabled: canChoosePickup,
                    icon: Icons.store_mall_directory_rounded,
                    title: 'Retiro en local',
                    subtitle: allowsPickup
                        ? 'Retiras en local'
                        : 'No disponible para estos productos',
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

/// Where the service is performed. It never changes the fulfillment: the
/// order is PICKUP and the merchant arranges the visit by phone.
class _ServicePlaceCard extends StatelessWidget {
  const _ServicePlaceCard({
    required this.place,
    required this.canChoose,
    required this.enabled,
    required this.restrictionMessage,
    required this.onChanged,
  });

  /// Null when the services are performed in different places.
  final _ServicePlace? place;
  final bool canChoose;
  final bool enabled;
  final String? restrictionMessage;
  final ValueChanged<_ServicePlace> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final restrictionText = restrictionMessage?.trim();
    final description = switch (place) {
      _ServicePlace.customerAddress =>
        'El profesional va a la dirección que indiques.',
      _ServicePlace.merchant => 'Te atienden en el local del comercio.',
      null =>
        'Cada servicio se realiza en un lugar distinto. Indica tu dirección '
            'para los que son a domicilio.',
    };

    return Card(
      key: const ValueKey('checkout_service_place'),
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Dónde se realiza el servicio?',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (canChoose)
              Row(
                children: [
                  Expanded(
                    child: _FulfillmentOptionCard(
                      key: const ValueKey('checkout_service_place_address'),
                      selected: place == _ServicePlace.customerAddress,
                      enabled: enabled,
                      icon: Icons.home_repair_service_rounded,
                      title: 'En mi domicilio',
                      subtitle: 'El profesional va',
                      onTap: () => onChanged(_ServicePlace.customerAddress),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _FulfillmentOptionCard(
                      key: const ValueKey('checkout_service_place_merchant'),
                      selected: place == _ServicePlace.merchant,
                      enabled: enabled,
                      icon: Icons.storefront_rounded,
                      title: 'En el local',
                      subtitle: 'Asistes al comercio',
                      onTap: () => onChanged(_ServicePlace.merchant),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Icon(
                    place == _ServicePlace.merchant
                        ? Icons.storefront_rounded
                        : Icons.home_repair_service_rounded,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      switch (place) {
                        _ServicePlace.customerAddress => 'En tu domicilio',
                        _ServicePlace.merchant => 'En el local',
                        null => 'En tu domicilio y en el local',
                      },
                      key: const ValueKey('checkout_service_place_fixed'),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Text(description, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.phone_in_talk_outlined,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'El comercio te llamará para acordar el día y la hora.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            if (restrictionText != null && restrictionText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                restrictionText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SeparateServicesCard extends StatelessWidget {
  const _SeparateServicesCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('checkout_separate_services'),
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.call_split_rounded, color: theme.colorScheme.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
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

class _CheckoutNotesCard extends StatelessWidget {
  const _CheckoutNotesCard({
    required this.controller,
    required this.enabled,
    required this.fulfillmentType,
    required this.isServiceOrder,
  });

  final TextEditingController controller;
  final bool enabled;
  final OrderFulfillmentType fulfillmentType;
  final bool isServiceOrder;

  @override
  Widget build(BuildContext context) {
    final hintText = isServiceOrder
        ? 'Ej: detalles del trabajo o cómo llegar'
        : fulfillmentType == OrderFulfillmentType.delivery
        ? 'Ej: tocar timbre, dejar en portería'
        : 'Ej: pasaré a retirar después de las 19:00';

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
}

class _ServiceTimePreferenceCard extends StatelessWidget {
  const _ServiceTimePreferenceCard({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  static const options = <String>[
    'Lo antes posible',
    'Hoy por la tarde',
    'Hoy por la noche',
    'Coordinar con el comercio',
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: DropdownButtonFormField<String>(
          key: const ValueKey('checkout_service_time_preference'),
          initialValue: value,
          decoration: const InputDecoration(
            labelText: '¿Cuándo preferís el servicio?',
            helperText: 'El comercio confirmará la disponibilidad.',
            prefixIcon: Icon(Icons.schedule_outlined),
          ),
          items: [
            for (final option in options)
              DropdownMenuItem<String>(value: option, child: Text(option)),
          ],
          onChanged: enabled
              ? (next) => next == null ? null : onChanged(next)
              : null,
        ),
      ),
    );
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

class _QuoteProblemCard extends StatelessWidget {
  const _QuoteProblemCard({required this.error, required this.onRetry});

  final OrderCreationException error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = switch (error.failure) {
      OrderCreationFailure.merchantClosed => 'El comercio está cerrado',
      OrderCreationFailure.merchantUnavailable => 'Comercio no disponible',
      OrderCreationFailure.fulfillmentNotAllowed ||
      OrderCreationFailure.invalidFulfillmentMode => 'Modalidad no disponible',
      OrderCreationFailure.currencyNotSupported => 'Moneda no admitida',
      OrderCreationFailure.unavailableProducts =>
        'Hay productos no disponibles',
      _ => 'No pudimos calcular el total',
    };
    return Card(
      key: const ValueKey('checkout_quote_problem'),
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: theme.colorScheme.error),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(error.message, style: theme.textTheme.bodySmall),
                  TextButton.icon(
                    key: const ValueKey('checkout_quote_retry'),
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Volver a calcular'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.title,
    required this.hint,
    required this.controller,
    required this.referenceController,
    required this.hasLocation,
    required this.isRequestingLocation,
    required this.enabled,
    required this.validator,
    required this.onCaptureLocation,
    required this.onClearLocation,
  });

  final String title;
  final String hint;
  final TextEditingController controller;
  final TextEditingController referenceController;
  final bool hasLocation;
  final bool isRequestingLocation;
  final bool enabled;
  final FormFieldValidator<String> validator;
  final VoidCallback onCaptureLocation;
  final VoidCallback onClearLocation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.location_on_outlined,
                    color: theme.colorScheme.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Solo GPS: este campo no abre el teclado.
            AppInputSurface(
              child: TextFormField(
                key: const ValueKey('checkout_address'),
                controller: controller,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Dirección',
                  hintText: hint,
                  helperText: hasLocation
                      ? 'Ubicación lista para usar.'
                      : 'Usa el botón para seleccionar tu ubicación.',
                ),
                validator: validator,
                readOnly: true,
                showCursor: false,
                enabled: enabled && !isRequestingLocation,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('checkout_use_current_location_button'),
              onPressed: !enabled || isRequestingLocation
                  ? null
                  : onCaptureLocation,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: isRequestingLocation
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
              label: Text(
                isRequestingLocation
                    ? 'Obteniendo ubicación...'
                    : hasLocation
                    ? 'Actualizar ubicación actual'
                    : 'Usar mi ubicación actual',
                textAlign: TextAlign.center,
              ),
            ),
            if (hasLocation) ...[
              const SizedBox(height: 8),
              Text(
                'Usaremos el punto seleccionado como destino.',
                style: theme.textTheme.bodySmall,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onClearLocation,
                  child: const Text('Quitar ubicación'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            AppFocusScrollField(
              child: TextFormField(
                key: const ValueKey('checkout_address_reference'),
                controller: referenceController,
                maxLength: 255,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                decoration: const InputDecoration(
                  labelText: 'Referencia (opcional)',
                  hintText: 'Ej: portón negro, piso 2, departamento B',
                ),
                enabled: enabled,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.controller,
    required this.enabled,
    required this.validator,
    this.isServiceOrder = false,
  });

  final TextEditingController controller;
  final bool enabled;
  final FormFieldValidator<String> validator;
  final bool isServiceOrder;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Contacto para este pedido',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              isServiceOrder
                  ? 'El comercio te llamará a este número para coordinar el '
                        'servicio. Si lo cambias aquí, tu perfil no se modifica.'
                  : 'Lo verán el comercio y el repartidor. Si lo cambias aquí, '
                        'tu perfil no se modifica.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            AppFocusScrollField(
              child: TextFormField(
                key: const ValueKey('checkout_contact_phone'),
                controller: controller,
                keyboardType: TextInputType.phone,
                maxLength: 30,
                decoration: InputDecoration(
                  labelText: isServiceOrder
                      ? 'Teléfono de contacto (obligatorio)'
                      : 'Teléfono de contacto',
                  hintText: 'Ej: 0981 123 456',
                ),
                validator: validator,
                enabled: enabled,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({
    required this.method,
    required this.cashController,
    required this.cashError,
    required this.total,
    required this.currency,
    required this.enabled,
    required this.onMethodChanged,
    required this.onCashChanged,
  });

  final OrderPaymentMethod? method;
  final TextEditingController cashController;
  final String? cashError;
  final num? total;
  final String currency;
  final bool enabled;
  final ValueChanged<OrderPaymentMethod> onMethodChanged;
  final VoidCallback onCashChanged;

  num? get _declaredCash {
    final raw = cashController.text.trim().replaceAll(RegExp(r'[.\s]'), '');
    if (raw.isEmpty) return null;
    return num.tryParse(raw.replaceAll(',', '.'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cash = _declaredCash;
    final total = this.total;
    // Change is an estimate from the server quote until the order exists.
    final change = cash != null && total != null && cash >= total
        ? cash - total
        : null;
    return Card(
      key: const ValueKey('checkout_payment_card'),
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('¿Cómo vas a pagar?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final option in OrderPaymentMethod.values) ...[
                  if (option != OrderPaymentMethod.values.first)
                    const SizedBox(width: 10),
                  Expanded(
                    child: _FulfillmentOptionCard(
                      key: ValueKey('checkout_payment_${option.name}'),
                      selected: method == option,
                      enabled: enabled,
                      icon: option == OrderPaymentMethod.cash
                          ? Icons.payments_outlined
                          : Icons.account_balance_outlined,
                      title: option.label,
                      subtitle: option == OrderPaymentMethod.cash
                          ? 'Al recibir'
                          : 'Coordinas el pago',
                      onTap: () => onMethodChanged(option),
                    ),
                  ),
                ],
              ],
            ),
            if (method == OrderPaymentMethod.transfer) ...[
              const SizedBox(height: 8),
              Text(
                'Elegir transferencia no confirma el pago: el comercio te '
                'indicará cómo realizarla.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (method == OrderPaymentMethod.cash) ...[
              const SizedBox(height: 12),
              AppFocusScrollField(
                child: TextFormField(
                  key: const ValueKey('checkout_cash_amount'),
                  controller: cashController,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: InputDecoration(
                    labelText: '¿Con cuánto pagás? (opcional)',
                    hintText: total == null
                        ? null
                        : 'Mínimo ${CurrencyFormatter.format(total, currency)}',
                    errorText: cashError,
                  ),
                  onChanged: (_) => onCashChanged(),
                  enabled: enabled,
                ),
              ),
              if (change != null && cashError == null) ...[
                const SizedBox(height: 4),
                Text(
                  'Vuelto estimado: ${CurrencyFormatter.format(change, currency)}',
                  key: const ValueKey('checkout_change_due'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CashUpdateCard extends StatelessWidget {
  const _CashUpdateCard({
    required this.controller,
    required this.errorText,
    required this.declaredCash,
    required this.total,
    required this.currency,
    required this.enabled,
  });

  final TextEditingController controller;
  final String? errorText;
  final double? declaredCash;
  final num? total;
  final String currency;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cash = declaredCash;
    final total = this.total;
    return Card(
      key: const ValueKey('checkout_cash_update_card'),
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Actualiza tu efectivo', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Indicaste que pagarías con '
              '${cash == null ? '-' : CurrencyFormatter.format(cash, currency)}, '
              'pero el nuevo total es '
              '${total == null ? '-' : CurrencyFormatter.format(total, currency)}.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            AppFocusScrollField(
              child: TextFormField(
                key: const ValueKey('checkout_cash_amount'),
                controller: controller,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: InputDecoration(
                  labelText: '¿Con cuánto pagás?',
                  errorText: errorText,
                ),
                enabled: enabled,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FixedFulfillmentCard extends StatelessWidget {
  const _FixedFulfillmentCard({required this.order, this.errorMessage});

  final OrderDetail? order;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = this.order;
    return Card(
      key: const ValueKey('checkout_fixed_fulfillment'),
      child: Padding(
        padding: AppInsets.card,
        child: Text(
          errorMessage ??
              (order == null
                  ? 'Cargando el pedido actual…'
                  : order.isServiceOrder
                  ? 'Pedido de servicios: solo puedes agregar otros servicios.'
                  : 'Modalidad del pedido: ${order.fulfillmentType.label}. '
                        'Solo puedes agregar ítems disponibles en esta modalidad.'),
          style: theme.textTheme.bodyMedium,
        ),
      ),
    );
  }
}

class _CheckoutItemsCard extends StatelessWidget {
  const _CheckoutItemsCard({
    required this.lines,
    required this.quote,
    required this.isQuoting,
    required this.isUpdatingOrder,
    required this.currentOrderTotal,
    required this.newOrderTotal,
    required this.currency,
    required this.availabilityIssues,
    required this.enabled,
    required this.onRemoveUnavailable,
    this.isServiceOrder = false,
  });

  final List<CheckoutLine> lines;
  final CatalogQuote? quote;
  final bool isQuoting;
  final bool isUpdatingOrder;
  final double? currentOrderTotal;
  final num? newOrderTotal;
  final String currency;
  final Map<String, String> availabilityIssues;
  final bool enabled;
  final ValueChanged<String> onRemoveUnavailable;
  final bool isServiceOrder;

  String _money(num? amount) {
    if (amount == null) return isQuoting ? 'Calculando…' : '—';
    return CurrencyFormatter.format(amount, currency);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quote = this.quote;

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
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: theme.colorScheme.onSurfaceVariant,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  isUpdatingOrder ? 'Ítems a agregar' : 'Tu pedido',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final line in lines)
              _CheckoutLineRow(
                line: line,
                quotedLine: quote?.lineFor(line.product.id),
                issue: availabilityIssues[line.product.id],
                amountText: _money(quote?.lineFor(line.product.id)?.lineTotal),
                enabled: enabled,
                onRemoveUnavailable: onRemoveUnavailable,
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
            if (isUpdatingOrder) ...[
              _SummaryRow(
                label: 'Total actual del pedido',
                value: _money(currentOrderTotal),
              ),
              const SizedBox(height: 4),
              _SummaryRow(label: 'Agregás', value: _money(quote?.subtotal)),
              const SizedBox(height: 4),
              _SummaryRow(
                key: const ValueKey('checkout_new_total'),
                label: 'Nuevo total',
                value: _money(newOrderTotal),
                isEmphasized: true,
              ),
              const SizedBox(height: 4),
              Text(
                'Los ítems que ya pediste mantienen su precio.',
                style: theme.textTheme.bodySmall,
              ),
            ] else ...[
              _SummaryRow(
                key: const ValueKey('checkout_subtotal'),
                label: 'Subtotal',
                value: _money(quote?.subtotal),
              ),
              const SizedBox(height: 4),
              // A service has no shipping: the merchant arranges it.
              if (!isServiceOrder) ...[
                _SummaryRow(
                  key: const ValueKey('checkout_delivery_fee'),
                  label: quote?.fulfillmentType.requiresAddress == false
                      ? 'Envío (retiro en local)'
                      : 'Envío',
                  value: _money(quote?.deliveryFee),
                ),
                const SizedBox(height: 4),
              ],
              _SummaryRow(
                key: const ValueKey('checkout_total_row'),
                label: 'Total',
                value: _money(quote?.total),
                isEmphasized: true,
              ),
              if (quote != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Importes calculados por el comercio. Si cambian antes de '
                  'confirmar, te pediremos aceptarlos de nuevo.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckoutLineRow extends StatelessWidget {
  const _CheckoutLineRow({
    required this.line,
    required this.quotedLine,
    required this.issue,
    required this.amountText,
    required this.enabled,
    required this.onRemoveUnavailable,
  });

  final CheckoutLine line;
  final CatalogQuoteLine? quotedLine;
  final String? issue;
  final String amountText;
  final bool enabled;
  final ValueChanged<String> onRemoveUnavailable;

  String get _title {
    if (line.product.type.isService) {
      // Informative only: the order does not book a time slot (F01/F05).
      if (line.quantity <= 1) return 'Servicio • ${line.product.name}';
      return '${line.quantity} servicios • ${line.product.name}';
    }
    return '${line.quantity} x ${line.product.name}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final issue = this.issue;
    final hasIssue = issue != null;
    return Container(
      key: ValueKey('checkout_line_${line.product.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: hasIssue ? const EdgeInsets.all(10) : EdgeInsets.zero,
      decoration: hasIssue
          ? BoxDecoration(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.42),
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
              color: hasIssue
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title, style: theme.textTheme.bodyMedium),
                if (line.product.type.isService &&
                    line.product.serviceDurationMinutes != null &&
                    line.product.serviceDurationMinutes! > 0)
                  Text(
                    'Duración estimada: ${line.product.serviceDurationMinutes} min',
                    style: theme.textTheme.bodySmall,
                  ),
                if (line.product.hasExplicitServiceMode)
                  Text(
                    'Modalidad: ${line.product.serviceMode.label}',
                    style: theme.textTheme.bodySmall,
                  ),
                if (issue != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    issue,
                    key: ValueKey('checkout_unavailable_${line.product.id}'),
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
          if (!hasIssue)
            Text(
              amountText,
              key: ValueKey('checkout_line_total_${line.product.id}'),
              style: theme.textTheme.titleSmall,
            ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    super.key,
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

  /// Catalog price × quantity, for the cart before the API quote. The order
  /// is always created with the quoted amounts.
  double get lineTotal => product.price * quantity;
}
