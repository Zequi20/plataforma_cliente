import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/location/device_location_service.dart';
import '../../../../core/location/location_geocoding_service.dart';
import '../../../../core/ui/app_theme.dart';
import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/phone_number.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../auth/domain/entities/profile_update.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../application/order_submission_service.dart';
import '../../data/order_payloads.dart';
import '../../domain/entities/custom_delivery_request.dart';
import '../../domain/entities/order_amounts.dart';
import '../../domain/entities/order_creation_attempt.dart';
import '../../domain/entities/order_drafts.dart';
import '../../domain/repositories/orders_repository.dart';
import '../models/selected_location.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';
import '../widgets/pending_order_attempt.dart';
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
  int _activeSection = 0;
  String _profilePhone = '';
  bool _savePhoneToProfile = true;
  final _cashController = TextEditingController();
  OrderPaymentMethod? _paymentMethod;

  /// Delivery estimate shown before the order is created (F04).
  CustomDeliveryQuote? _estimate;
  bool _isEstimating = false;
  String? _estimateError;
  int _estimateSequence = 0;

  /// Unresolved creation attempt of this account (H03).
  OrderCreationAttempt? _pendingAttempt;
  bool _isResolvingAttempt = false;

  @override
  void initState() {
    super.initState();
    _profilePhone = normalizePhoneNumber(
      ref.read(authViewModelProvider).user?.phone ?? '',
    );
    _phoneController.text = _profilePhone;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPendingAttempt());
  }

  Future<void> _loadPendingAttempt() async {
    final accountId = ref.read(currentOrderAccountIdProvider);
    if (accountId == null) return;
    final attempt = await ref
        .read(orderSubmissionServiceProvider)
        .pendingAttempt(accountId);
    if (mounted) setState(() => _pendingAttempt = attempt);
  }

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

  CustomDeliveryLocation? _customLocation(
    SelectedLocation? location, {
    String? label,
  }) {
    if (location == null) return null;
    return CustomDeliveryLocation(
      label: label,
      address: location.displayAddress,
      latitude: location.latitude,
      longitude: location.longitude,
    );
  }

  /// Asks the API for the delivery estimate once both points are known.
  Future<void> _refreshEstimate() async {
    final origin = _customLocation(_originLocation);
    final destination = _customLocation(_destinationLocation);
    if (origin == null || destination == null) {
      if (mounted) setState(() => _estimate = null);
      return;
    }
    final sequence = ++_estimateSequence;
    setState(() {
      _isEstimating = true;
      _estimateError = null;
    });
    try {
      final estimate = await ref
          .read(ordersRepositoryProvider)
          .quoteCustomOrder(origin: origin, destination: destination);
      if (!mounted || sequence != _estimateSequence) return;
      setState(() {
        _estimate = estimate;
        _isEstimating = false;
      });
    } catch (error) {
      if (!mounted || sequence != _estimateSequence) return;
      setState(() {
        _estimate = null;
        _isEstimating = false;
        _estimateError = error is OrderCreationException
            ? error.message
            : 'No pudimos estimar el envío ahora.';
      });
    }
  }

  /// A valid phone that differs from the profile one can be saved there.
  bool get _offersSavingPhone {
    final typedPhone = _phoneController.text;
    return isValidProfilePhone(typedPhone) &&
        normalizePhoneNumber(typedPhone) != _profilePhone;
  }

  Future<void> _savePhoneInProfile(String phone) async {
    try {
      await ref
          .read(authViewModelProvider.notifier)
          .updateProfile(ProfileUpdate.phone(phone));
    } on AuthActionException {
      // The order is already placed; the phone can be saved later in Cuenta.
    }
  }

  @override
  void dispose() {
    _originNameController.dispose();
    _originAddressController.dispose();
    _productController.dispose();
    _destinationAddressController.dispose();
    _notesController.dispose();
    _phoneController.dispose();
    _cashController.dispose();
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
                  if (_pendingAttempt != null) ...[
                    PendingOrderAttemptCard(
                      attempt: _pendingAttempt!,
                      isBusy: _isResolvingAttempt,
                      onVerify: _verifyPendingAttempt,
                      onReview: _reviewPendingAttempt,
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  const _IntroCard(),
                  const SizedBox(height: AppSpacing.md),
                  _GuidedSection(
                    key: const ValueKey('custom_section_pickup'),
                    step: 1,
                    title: 'Retiro',
                    description: 'Dónde debemos retirar o comprar.',
                    status: _sectionStatus(0, _originLocation != null),
                    summary: _originSummary(),
                    onEdit: () => _activateSectionAndEditLocation(0),
                    onContinue: () => _continueFromSection(0),
                    child: _CustomLocationPicker(
                      title: 'Retirar en',
                      description: 'Indica dónde debemos retirar tu pedido.',
                      nameController: _originNameController,
                      nameFieldKey: const ValueKey('custom_origin_name'),
                      addressLabel: 'Dirección de retiro',
                      addressController: _originAddressController,
                      addressFieldKey: const ValueKey('custom_origin_address'),
                      searchButtonKey: const ValueKey('custom_origin_search'),
                      mapButtonKey: const ValueKey('custom_origin_select_map'),
                      location: _originLocation,
                      isBusy: _isLocationBusy(origin: true),
                      currentLocationButtonKey: const ValueKey(
                        'custom_origin_current_location',
                      ),
                      onAddressChanged: (value) {
                        _clearLocationAfterAddressEdit(value, origin: true);
                        setState(() {});
                      },
                      onSearchAddress: () => _searchAddress(origin: true),
                      onOpenMap: () => _openLocationMap(origin: true),
                      onEditLocation: () => _editLocation(origin: true),
                      onUseCurrentLocation: () =>
                          _captureCurrentLocation(origin: true),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GuidedSection(
                    key: const ValueKey('custom_section_delivery'),
                    step: 2,
                    title: 'Entrega',
                    description: 'Dónde debemos entregar tu pedido.',
                    status: _sectionStatus(1, _destinationLocation != null),
                    summary: _destinationSummary(),
                    onEdit: () => _activateSectionAndEditLocation(1),
                    onContinue: () => _continueFromSection(1),
                    child: _CustomLocationPicker(
                      title: 'Entregar en',
                      description: 'Indica dónde debemos entregar tu pedido.',
                      addressController: _destinationAddressController,
                      addressLabel: 'Dirección de entrega',
                      addressFieldKey: const ValueKey(
                        'custom_destination_address',
                      ),
                      searchButtonKey: const ValueKey(
                        'custom_destination_search',
                      ),
                      mapButtonKey: const ValueKey(
                        'custom_destination_select_map',
                      ),
                      location: _destinationLocation,
                      isBusy: _isLocationBusy(origin: false),
                      currentLocationButtonKey: const ValueKey(
                        'custom_destination_current_location',
                      ),
                      onAddressChanged: (value) {
                        _clearLocationAfterAddressEdit(value, origin: false);
                        setState(() {});
                      },
                      onSearchAddress: () => _searchAddress(origin: false),
                      onOpenMap: () => _openLocationMap(origin: false),
                      onEditLocation: () => _editLocation(origin: false),
                      onUseCurrentLocation: () =>
                          _captureCurrentLocation(origin: false),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GuidedSection(
                    key: const ValueKey('custom_section_request'),
                    step: 3,
                    title: 'Qué debemos retirar/comprar',
                    description: 'Describe el producto, paquete o encargo.',
                    status: _sectionStatus(
                      2,
                      _productController.text.trim().isNotEmpty,
                    ),
                    summary: _productSummary(),
                    onEdit: () => _activateSection(2),
                    onContinue: () => _continueFromSection(2),
                    child: _OrderDetailsSection(
                      controller: _productController,
                      validator: _requiredField,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GuidedSection(
                    key: const ValueKey('custom_section_additional'),
                    step: 4,
                    title: 'Datos adicionales',
                    description: 'Cómo contactarte y cualquier indicación.',
                    status: _sectionStatus(
                      3,
                      _phoneController.text.trim().length >= 6,
                    ),
                    summary: _additionalSummary(),
                    onEdit: () => _activateSection(3),
                    onContinue: () => _continueFromSection(3),
                    child: _AdditionalDetailsSection(
                      phoneController: _phoneController,
                      notesController: _notesController,
                      offersSavingPhone: _offersSavingPhone,
                      savePhoneToProfile: _savePhoneToProfile,
                      onSavePhoneChanged: (value) =>
                          setState(() => _savePhoneToProfile = value),
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GuidedSection(
                    key: const ValueKey('custom_section_review'),
                    step: 5,
                    title: 'Revisión y solicitud',
                    description: 'Verifica todo antes de enviar el pedido.',
                    status: _sectionStatus(4, _allRequiredSectionsComplete),
                    summary: 'Revisa los datos y solicita el envío.',
                    onEdit: () => _activateSection(4),
                    showContinue: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _CustomDeliverySummary(
                          origin: _originLocation?.displayAddress,
                          destination: _destinationLocation?.displayAddress,
                          detailsController: _productController,
                          phoneController: _phoneController,
                          notesController: _notesController,
                          estimate: _estimate,
                          isEstimating: _isEstimating,
                          estimateError: _estimateError,
                          onRetryEstimate: _refreshEstimate,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _CustomPaymentSection(
                          method: _paymentMethod,
                          cashController: _cashController,
                          enabled: !_isSubmitting,
                          onMethodChanged: (method) =>
                              setState(() => _paymentMethod = method),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: AppBottomActionBar(
          leading: Text(_priceExplanation),
          trailing: FilledButton(
            key: const ValueKey('submit_custom_delivery'),
            onPressed: _isSubmitting || _pendingAttempt != null
                ? null
                : _handleBottomAction,
            child: _isSubmitting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_bottomActionLabel),
          ),
        ),
      ),
    );
  }

  ThemeData _themeForCustomDelivery(BuildContext context) {
    return AppTheme.elPonceLightTheme(Theme.of(context));
  }

  bool get _allRequiredSectionsComplete =>
      _originLocation != null &&
      _destinationLocation != null &&
      _productController.text.trim().isNotEmpty &&
      _phoneController.text.trim().length >= 6;

  String get _bottomActionLabel {
    if (_activeSection == 4) return 'Solicitar envío';
    if (_allRequiredSectionsComplete) return 'Revisar pedido';
    return 'Continuar';
  }

  String get _priceExplanation {
    final estimate = _estimate;
    if (estimate == null) {
      return 'Envío: te mostramos un estimado antes de solicitar. El precio final se confirma después.';
    }
    return 'Envío estimado: '
        '${CurrencyFormatter.format(estimate.estimatedDeliveryCost, estimate.currency)}. '
        'La compra y el precio final se confirman después.';
  }

  void _handleBottomAction() {
    if (_activeSection == 4) {
      if (!_allRequiredSectionsComplete) {
        _showMessage(
          'Completa retiro, entrega, detalle del pedido y teléfono para solicitar el envío.',
          type: AppToastType.info,
        );
        return;
      }
      _submit();
      return;
    }
    if (_allRequiredSectionsComplete) {
      setState(() => _activeSection = 4);
      if (_estimate == null && !_isEstimating) unawaited(_refreshEstimate());
      return;
    }
    _continueFromSection(_activeSection);
  }

  _GuidedSectionStatus _sectionStatus(int index, bool isComplete) {
    if (_activeSection == index) return _GuidedSectionStatus.active;
    if (isComplete) return _GuidedSectionStatus.completed;
    return _GuidedSectionStatus.pending;
  }

  void _activateSection(int index) {
    if (!mounted) return;
    setState(() => _activeSection = index);
  }

  void _activateSectionAndEditLocation(int index) {
    setState(() {
      _activeSection = index;
      if (index == 0) {
        _originLocation = null;
      } else {
        _destinationLocation = null;
      }
    });
  }

  void _continueFromSection(int index) {
    final isValid = switch (index) {
      0 => _originLocation != null,
      1 => _destinationLocation != null,
      2 => _productController.text.trim().isNotEmpty,
      3 => _phoneController.text.trim().length >= 6,
      _ => true,
    };
    if (!isValid) {
      _showMessage(switch (index) {
        0 => 'Confirma el lugar de retiro para continuar.',
        1 => 'Confirma el lugar de entrega para continuar.',
        2 => 'Describe qué debemos retirar o comprar.',
        _ => 'Ingresa un teléfono válido para continuar.',
      }, type: AppToastType.info);
      return;
    }
    setState(() => _activeSection = (index + 1).clamp(0, 4));
  }

  String _originSummary() {
    final name = _originNameController.text.trim();
    final address = _originLocation?.displayAddress;
    if (address == null || address.isEmpty) return 'Pendiente de confirmar';
    return name.isEmpty ? address : '$name · $address';
  }

  String _destinationSummary() =>
      _destinationLocation?.displayAddress ?? 'Pendiente de confirmar';

  String _productSummary() => _productController.text.trim().isEmpty
      ? 'Pendiente de completar'
      : _productController.text.trim();

  String _additionalSummary() {
    final phone = _phoneController.text.trim();
    final notes = _notesController.text.trim();
    if (phone.isEmpty) return 'Pendiente de completar';
    return notes.isEmpty ? phone : '$phone · Con indicaciones';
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

  void _editLocation({required bool origin}) {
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
    unawaited(_refreshEstimate());
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final originLocation = _originLocation;
    final destinationLocation = _destinationLocation;
    if (originLocation == null || destinationLocation == null) {
      _showMessage('Confirma dónde retiramos y dónde entregamos tu pedido.');
      return;
    }
    final paymentMethod = _paymentMethod;
    if (paymentMethod == null) {
      _showMessage('Elige cómo vas a pagar para solicitar el envío.');
      return;
    }
    final accountId = ref.read(currentOrderAccountIdProvider);
    if (accountId == null) {
      _showMessage('Necesitas una sesión activa para solicitar el envío.');
      return;
    }
    num? cashAmount;
    final rawCash = _cashController.text.trim();
    if (paymentMethod == OrderPaymentMethod.cash && rawCash.isNotEmpty) {
      cashAmount = num.tryParse(rawCash);
      if (cashAmount == null || cashAmount <= 0) {
        _showMessage('Ingresa un monto de efectivo válido.');
        return;
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final originLabel = _originNameController.text.trim();
      final payload = buildCustomOrderPayload(
        CustomOrderDraft(
          request: CustomDeliveryRequest(
            origin: CustomDeliveryLocation(
              label: originLabel,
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
          ),
          payment: OrderPaymentSelection(
            method: paymentMethod,
            cashAmount: cashAmount,
          ),
          notes: _nullableText(_notesController.text),
        ),
      );
      final outcome = await ref
          .read(orderSubmissionServiceProvider)
          .submit(
            accountId: accountId,
            kind: OrderCreationKind.custom,
            payload: payload,
            summary: OrderAttemptSummary(
              title: originLabel.isEmpty
                  ? 'Pedido libre'
                  : 'Pedido libre · $originLabel',
            ),
          );
      if (!mounted) return;
      switch (outcome) {
        case OrderSubmissionCreated(:final result):
          setState(() => _pendingAttempt = null);
          ref.invalidate(ordersHistoryViewModelProvider);
          if (_offersSavingPhone && _savePhoneToProfile) {
            unawaited(
              _savePhoneInProfile(normalizePhoneNumber(_phoneController.text)),
            );
          }
          await _showCreatedDialog(result);
        case OrderSubmissionRejected(:final error):
          _showMessage(error.message);
        default:
          final pending = await showSubmissionOutcomeDialog(context, outcome);
          if (mounted) setState(() => _pendingAttempt = pending);
      }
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
              : 'Costo estimado de entrega: ${CurrencyFormatter.format(estimate, result.currency)}. '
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

enum _GuidedSectionStatus { pending, active, completed }

class _GuidedSection extends StatelessWidget {
  const _GuidedSection({
    super.key,
    required this.step,
    required this.title,
    required this.description,
    required this.status,
    required this.summary,
    required this.child,
    required this.onEdit,
    this.onContinue,
    this.showContinue = true,
  });

  final int step;
  final String title;
  final String description;
  final _GuidedSectionStatus status;
  final String summary;
  final Widget child;
  final VoidCallback onEdit;
  final VoidCallback? onContinue;
  final bool showContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isActive = status == _GuidedSectionStatus.active;
    final isCompleted = status == _GuidedSectionStatus.completed;
    final color = isCompleted
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      decoration: BoxDecoration(
        color: isActive
            ? theme.colorScheme.surface.withValues(alpha: 0.72)
            : Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      padding: isActive ? AppInsets.card : const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isCompleted
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: isCompleted
                    ? Icon(Icons.check_rounded, size: 18, color: color)
                    : Text('$step', style: theme.textTheme.labelLarge),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      isCompleted ? summary : description,
                      maxLines: isCompleted ? 2 : null,
                      overflow: isCompleted ? TextOverflow.ellipsis : null,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCompleted)
                TextButton(
                  key: ValueKey('custom_section_edit_$step'),
                  onPressed: onEdit,
                  child: const Text('Editar'),
                ),
            ],
          ),
          if (isActive) ...[
            const SizedBox(height: AppSpacing.md),
            child,
            if (showContinue && onContinue != null) ...[
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: ValueKey('custom_section_continue_$step'),
                  onPressed: onContinue,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Continuar'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _AdditionalDetailsSection extends StatelessWidget {
  const _AdditionalDetailsSection({
    required this.phoneController,
    required this.notesController,
    required this.offersSavingPhone,
    required this.savePhoneToProfile,
    required this.onSavePhoneChanged,
    required this.onChanged,
  });

  final TextEditingController phoneController;
  final TextEditingController notesController;
  final bool offersSavingPhone;
  final bool savePhoneToProfile;
  final ValueChanged<bool> onSavePhoneChanged;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppFocusScrollField(
          child: TextFormField(
            key: const ValueKey('custom_contact_phone'),
            controller: phoneController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            onChanged: (_) => onChanged(),
            decoration: const InputDecoration(
              labelText: 'Teléfono de contacto',
              hintText: '+595 981 123456',
              helperText: 'Lo usaremos si necesitamos confirmar algún detalle.',
            ),
            validator: (value) {
              if ((value?.trim().length ?? 0) < 6) {
                return 'Ingresa un teléfono válido.';
              }
              return null;
            },
          ),
        ),
        if (offersSavingPhone)
          CheckboxListTile(
            key: const ValueKey('custom_save_phone_checkbox'),
            value: savePhoneToProfile,
            onChanged: (value) => onSavePhoneChanged(value ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Guardar este teléfono en mi perfil'),
          ),
        const SizedBox(height: AppSpacing.md),
        AppFocusScrollField(
          child: TextFormField(
            key: const ValueKey('custom_notes'),
            controller: notesController,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => onChanged(),
            decoration: const InputDecoration(
              labelText: 'Referencia para el repartidor (opcional)',
              hintText:
                  'Piso, portón, horario o indicación para encontrar el lugar',
              helperText:
                  'No reemplaza la dirección; agrega detalles para la entrega.',
            ),
          ),
        ),
      ],
    );
  }
}

class _OrderDetailsSection extends StatelessWidget {
  const _OrderDetailsSection({
    required this.controller,
    required this.validator,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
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
            onChanged: onChanged,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.newline,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: '¿Qué tenemos que retirar o comprar?',
              hintText:
                  'Ej.: 2 cajas de té, marca específica y retirar a nombre de Juan',
              helperText:
                  'Incluye productos, cantidades, marcas o instrucciones necesarias.',
            ),
            validator: validator,
          ),
        ),
      ],
    );
  }
}

class _CustomDeliverySummary extends StatelessWidget {
  const _CustomDeliverySummary({
    required this.origin,
    required this.destination,
    required this.detailsController,
    required this.phoneController,
    required this.notesController,
    required this.estimate,
    required this.isEstimating,
    required this.estimateError,
    required this.onRetryEstimate,
  });

  final String? origin;
  final String? destination;
  final TextEditingController detailsController;
  final TextEditingController phoneController;
  final TextEditingController notesController;
  final CustomDeliveryQuote? estimate;
  final bool isEstimating;
  final String? estimateError;
  final VoidCallback onRetryEstimate;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        detailsController,
        phoneController,
        notesController,
      ]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final hasNotes = notesController.text.trim().isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Resumen del pedido', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            _SummaryRow(label: 'Retiro', value: origin),
            _SummaryRow(label: 'Entrega', value: destination),
            _SummaryRow(label: 'Pedido', value: detailsController.text),
            _SummaryRow(label: 'Contacto', value: phoneController.text),
            if (hasNotes)
              _SummaryRow(label: 'Referencia', value: notesController.text),
            const SizedBox(height: AppSpacing.sm),
            _PriceSummary(
              estimate: estimate,
              isEstimating: isEstimating,
              estimateError: estimateError,
              onRetry: onRetryEstimate,
            ),
          ],
        );
      },
    );
  }
}

class _PriceSummary extends StatelessWidget {
  const _PriceSummary({
    required this.estimate,
    required this.isEstimating,
    required this.estimateError,
    required this.onRetry,
  });

  final CustomDeliveryQuote? estimate;
  final bool isEstimating;
  final String? estimateError;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final estimate = this.estimate;
    final distance = estimate?.distanceKm;
    return Container(
      key: const ValueKey('custom_price_summary'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Información de precio', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          if (estimate != null)
            Text(
              'Envío estimado: '
              '${CurrencyFormatter.format(estimate.estimatedDeliveryCost, estimate.currency)}'
              '${distance == null ? '' : ' (${distance.toString().replaceAll('.', ',')} km)'}.',
              key: const ValueKey('custom_delivery_estimate'),
              style: theme.textTheme.bodyMedium,
            )
          else if (isEstimating)
            Text(
              'Calculando el envío estimado…',
              style: theme.textTheme.bodySmall,
            )
          else if (estimateError != null) ...[
            Text(estimateError!, style: theme.textTheme.bodySmall),
            TextButton(
              onPressed: onRetry,
              child: const Text('Volver a estimar'),
            ),
          ],
          Text(
            'Compra: el costo de lo que pidas se confirma al retirarlo.',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            'Total: el repartidor confirma el precio final antes de retirar; '
            'lo verás en el seguimiento.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _CustomPaymentSection extends StatelessWidget {
  const _CustomPaymentSection({
    required this.method,
    required this.cashController,
    required this.enabled,
    required this.onMethodChanged,
  });

  final OrderPaymentMethod? method;
  final TextEditingController cashController;
  final bool enabled;
  final ValueChanged<OrderPaymentMethod> onMethodChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('custom_payment_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('¿Cómo vas a pagar?', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final option in OrderPaymentMethod.values)
              ChoiceChip(
                key: ValueKey('custom_payment_${option.name}'),
                label: Text(option.label),
                selected: method == option,
                onSelected: enabled ? (_) => onMethodChanged(option) : null,
              ),
          ],
        ),
        if (method == OrderPaymentMethod.transfer)
          Text(
            'Elegir transferencia no confirma el pago; se coordina al confirmar el precio.',
            style: theme.textTheme.bodySmall,
          ),
        if (method == OrderPaymentMethod.cash) ...[
          const SizedBox(height: AppSpacing.sm),
          AppFocusScrollField(
            child: TextFormField(
              key: const ValueKey('custom_cash_amount'),
              controller: cashController,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: const InputDecoration(
                labelText: '¿Con cuánto pagás? (opcional)',
                helperText:
                    'El vuelto se calcula cuando se confirme el precio final.',
              ),
              enabled: enabled,
            ),
          ),
        ],
      ],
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
    if (resolvedValue == null || resolvedValue.isEmpty) {
      return const SizedBox.shrink();
    }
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
            child: Text(resolvedValue, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, AppSpacing.md),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.delivery_dining_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Text(
                  'Nos encargamos de retirar o comprar lo que necesitas y llevarlo al destino que indiques. El comercio confirma disponibilidad y precio antes de completar el pedido.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmedLocationSummary extends StatelessWidget {
  const _ConfirmedLocationSummary({
    required this.name,
    required this.location,
    required this.onEdit,
  });

  final String? name;
  final SelectedLocation location;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final placeName = name?.trim();
    final hasPlaceName = placeName != null && placeName.isNotEmpty;
    return Container(
      key: const ValueKey('confirmed_location_summary'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasPlaceName)
                      Text(placeName, style: theme.textTheme.titleSmall),
                    Text(
                      location.displayAddress,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _coordinateLabel(location),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('confirmed_location_edit'),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Editar'),
            ),
          ),
        ],
      ),
    );
  }

  String _coordinateLabel(SelectedLocation value) {
    final latitude = value.latitude.toStringAsFixed(5);
    final longitude = value.longitude.toStringAsFixed(5);
    return 'Coordenadas: $latitude, $longitude';
  }
}

class _CustomLocationPicker extends StatelessWidget {
  const _CustomLocationPicker({
    required this.title,
    required this.description,
    required this.addressController,
    required this.addressLabel,
    required this.addressFieldKey,
    required this.searchButtonKey,
    required this.mapButtonKey,
    required this.location,
    required this.isBusy,
    required this.currentLocationButtonKey,
    required this.onAddressChanged,
    required this.onSearchAddress,
    required this.onOpenMap,
    required this.onEditLocation,
    required this.onUseCurrentLocation,
    this.nameController,
    this.nameFieldKey,
  });

  final String title;
  final String description;
  final TextEditingController? nameController;
  final Key? nameFieldKey;
  final TextEditingController addressController;
  final String addressLabel;
  final Key addressFieldKey;
  final Key searchButtonKey;
  final Key mapButtonKey;
  final SelectedLocation? location;
  final bool isBusy;
  final Key currentLocationButtonKey;
  final ValueChanged<String> onAddressChanged;
  final VoidCallback onSearchAddress;
  final VoidCallback onOpenMap;
  final VoidCallback onEditLocation;
  final VoidCallback onUseCurrentLocation;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(description, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.md),
        if (location == null) ...[
          if (nameController != null) ...[
            AppFocusScrollField(
              child: TextFormField(
                key: nameFieldKey,
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del lugar (opcional)',
                  hintText: 'Ej.: Ferretería Central',
                  helperText:
                      'Puedes indicar el nombre del comercio o de una persona.',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppFocusScrollField(
            child: TextFormField(
              key: addressFieldKey,
              controller: addressController,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.search,
              onChanged: onAddressChanged,
              onFieldSubmitted: (_) => onSearchAddress(),
              decoration: InputDecoration(
                labelText: addressLabel,
                hintText: 'Ej.: Av. España 1234, Asunción',
                helperText:
                    'Indica calle, número, barrio o un punto reconocible.',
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
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                key: mapButtonKey,
                onPressed: isBusy ? null : onOpenMap,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Seleccionar en el mapa'),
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
        ] else
          _ConfirmedLocationSummary(
            name: nameController?.text,
            location: location!,
            onEdit: onEditLocation,
          ),
      ],
    );
  }
}
