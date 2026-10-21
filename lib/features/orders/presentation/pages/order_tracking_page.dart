import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/utils/business_datetime.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/estimated_delivery_formatter.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/repositories/catalog_repository.dart';
import '../../../catalog/presentation/pages/commerce_page.dart';
import '../../../catalog/presentation/viewmodels/catalog_viewmodel.dart';
import '../../domain/entities/courier_location.dart';
import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/repositories/orders_repository.dart';
import '../realtime/orders_realtime_service.dart';
import '../realtime/order_realtime_update.dart';
import '../models/order_checkout_result.dart';
import 'order_confirmation_page.dart';
import '../utils/order_status_presenter.dart';
import '../viewmodels/courier_location_viewmodel.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';
import '../viewmodels/operational_messages_viewmodel.dart';
import '../widgets/courier_location_map.dart';
import '../widgets/operational_message_history_card.dart';
import '../widgets/order_status_chip.dart';
import '../utils/order_payment_presenter.dart';
import '../../domain/entities/order_amounts.dart';

class OrderTrackingPage extends ConsumerStatefulWidget {
  const OrderTrackingPage({
    super.key,
    required this.orderId,
    this.initialMessageId,
  });

  final String orderId;
  final String? initialMessageId;

  @override
  ConsumerState<OrderTrackingPage> createState() => _OrderTrackingPageState();
}

class _OrderTrackingPageState extends ConsumerState<OrderTrackingPage> {
  late final OrdersRealtimeService _realtime;
  bool _isNavigatingToCommerce = false;
  bool _isCanceling = false;
  bool _isUpdatingPayment = false;
  bool _hasShownDeliveredConfirmation = false;

  @override
  void initState() {
    super.initState();
    _realtime = ref.read(ordersRealtimeServiceProvider);
    _realtime.watchOrder(widget.orderId);
    final messageId = widget.initialMessageId?.trim();
    if (messageId != null && messageId.isNotEmpty) {
      ref
          .read(operationalMessagesViewModelProvider(widget.orderId).notifier)
          .markAsRead(messageId);
    }
  }

  @override
  void didUpdateWidget(covariant OrderTrackingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId == widget.orderId) return;

    _realtime.unwatchOrder(oldWidget.orderId);
    _realtime.watchOrder(widget.orderId);
  }

  @override
  void dispose() {
    _realtime.unwatchOrder(widget.orderId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detailState = ref.watch(orderDetailProvider(widget.orderId));
    final realtimeUpdate = ref.watch(
      orderRealtimeUpdatesProvider.select(
        (updates) => updates[widget.orderId.trim()],
      ),
    );
    final loadedOrder = detailState.valueOrNull;
    final currentOrder = loadedOrder == null
        ? null
        : orderDetailWithRealtimeUpdate(loadedOrder, realtimeUpdate);
    _scheduleDeliveredConfirmation(currentOrder);
    final shouldTrackCourier =
        currentOrder != null &&
        OrderStatusPresenter.canTrackCourier(
          currentOrder.status,
          fulfillmentType: currentOrder.fulfillmentType,
        );
    final AsyncValue<CourierLocation?> courierLocationState = shouldTrackCourier
        ? ref.watch(courierLocationProvider(widget.orderId))
        : const AsyncData<CourierLocation?>(null);
    final realtimeCourierLocation = shouldTrackCourier
        ? ref.watch(realtimeCourierLocationProvider(widget.orderId))
        : null;
    final AsyncValue<DeliveryLocation?> userLocationState = shouldTrackCourier
        ? ref.watch(orderTrackingUserLocationProvider(widget.orderId))
        : const AsyncData<DeliveryLocation?>(null);
    final courierLocation = _latestCourierLocation(
      courierLocationState.valueOrNull,
      realtimeCourierLocation,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Pedido #${widget.orderId}')),
      body: AppGradientSurface(
        child: RefreshIndicator(
          onRefresh: _refreshTracking,
          child: detailState.when(
            loading: _buildLoadingState,
            error: (error, _) => _ErrorState(
              message: _resolveTrackingErrorMessage(error),
              onRetry: () {
                ref.invalidate(orderDetailProvider(widget.orderId));
              },
            ),
            data: (order) {
              final presentedOrder = orderDetailWithRealtimeUpdate(
                order,
                realtimeUpdate,
              );
              return _OrderTrackingContent(
                order: presentedOrder,
                courierLocation: courierLocation,
                userLocation:
                    userLocationState.valueOrNull ?? order.deliveryLocation,
                isCurrentUserLocation: userLocationState.valueOrNull != null,
                isCourierLocationLoading:
                    courierLocation == null && courierLocationState.isLoading,
                courierLocationError: courierLocation == null
                    ? courierLocationState.error
                    : null,
                isUserLocationLoading:
                    userLocationState.valueOrNull == null &&
                    userLocationState.isLoading,
                userLocationError: userLocationState.valueOrNull == null
                    ? userLocationState.error
                    : null,
                isOpeningCommerce: _isNavigatingToCommerce,
                isCanceling: _isCanceling,
                addItemsUnavailableReason: _addItemsUnavailableReason(
                  presentedOrder,
                ),
                onOpenCommerce: () => _openCommerce(presentedOrder),
                onCancelOrder: () => _cancelOrder(presentedOrder),
                onRetryCourierLocation: () {
                  ref.invalidate(courierLocationProvider(widget.orderId));
                },
                onRetryUserLocation: () {
                  ref.invalidate(
                    orderTrackingUserLocationProvider(widget.orderId),
                  );
                },
                isUpdatingPayment: _isUpdatingPayment,
                onUpdatePayment: () => _updatePayment(presentedOrder),
              );
            },
          ),
        ),
      ),
    );
  }

  void _scheduleDeliveredConfirmation(OrderDetail? order) {
    if (order == null ||
        _hasShownDeliveredConfirmation ||
        OrderStatusPresenter.normalize(order.status) != 'DELIVERED') {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasShownDeliveredConfirmation) return;
      _hasShownDeliveredConfirmation = true;
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => OrderConfirmationPage(
            order: OrderConfirmationData.fromOrderDetail(order),
          ),
        ),
      );
    });
  }

  Future<void> _openCommerce(OrderDetail order) async {
    if (_isNavigatingToCommerce) return;
    if (!OrderStatusPresenter.canAddItems(order.status)) {
      _showMessage('Ya no es posible agregar productos a este pedido.');
      return;
    }
    if (order.version == null) {
      _showMessage('Actualiza el pedido para ver la información más reciente.');
      return;
    }

    final merchantId = order.merchantId?.trim() ?? '';
    final merchantName = order.merchantName?.trim() ?? '';
    if (merchantId.isEmpty && merchantName.isEmpty) {
      _showMessage('No pudimos identificar el comercio de este pedido.');
      return;
    }

    setState(() {
      _isNavigatingToCommerce = true;
    });

    try {
      final commerce = await _loadCommerceForOrder(
        merchantId: merchantId,
        merchantName: merchantName,
      );
      if (!mounted) return;

      if (commerce == null) {
        _showMessage('No encontramos el comercio asociado a este pedido.');
        return;
      }
      if (!commerce.isOpen) {
        _showMessage(
          'Este comercio está cerrado ahora. Intenta nuevamente durante su horario de atención.',
        );
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => CommercePage(
            commerce: commerce,
            orderIdToUpdate: order.id,
            orderVersionToUpdate: order.version,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is CatalogException
          ? error.message.trim()
          : 'No pudimos abrir el comercio. Intenta nuevamente.';
      _showMessage(
        message.isEmpty
            ? 'No pudimos abrir el comercio. Intenta nuevamente.'
            : message,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isNavigatingToCommerce = false;
        });
      }
    }
  }

  Future<void> _cancelOrder(OrderDetail order) async {
    if (_isCanceling) return;
    final version = order.version;
    if (version == null) {
      _showMessage('Actualiza el pedido para ver la información más reciente.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Cancelar el pedido?'),
        content: const Text('El comercio todavía no lo aceptó.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Volver'),
          ),
          TextButton(
            key: const ValueKey('confirm_cancel_order_button'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isCanceling = true);
    try {
      final canceled = await _requestCancellation(order.id, version);
      ref
          .read(orderRealtimeUpdatesProvider.notifier)
          .apply(
            OrderRealtimeUpdate(
              orderId: widget.orderId.trim(),
              status: canceled.status,
              version: canceled.version,
              updatedAt: canceled.updatedAt,
            ),
          );
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(ordersHistoryViewModelProvider);
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'Cancelaste el pedido.',
        type: AppToastType.success,
      );
    } on OrderCancellationException catch (error) {
      if (!mounted) return;
      switch (error.failure) {
        case OrderCancellationFailure.notCancelable:
        case OrderCancellationFailure.versionConflict:
          // Reload so the screen shows the state that blocked the request.
          ref.invalidate(orderDetailProvider(widget.orderId));
          _showMessage(OrderCancellationException.notCancelableMessage);
        case OrderCancellationFailure.notFound:
          ref.invalidate(ordersHistoryViewModelProvider);
          _showMessage(error.message);
          Navigator.of(context).maybePop();
        default:
          _showMessage(error.message);
      }
    } catch (_) {
      _showMessage('No pudimos cancelar el pedido. Intenta nuevamente.');
    } finally {
      if (mounted) setState(() => _isCanceling = false);
    }
  }

  /// Lets the customer settle CASH_AMOUNT_PENDING with a new cash amount or
  /// by switching to transfer. The app never raises the cash on its own.
  Future<void> _updatePayment(OrderDetail order) async {
    if (_isUpdatingPayment) return;
    final version = order.version;
    final total = order.totalAmount;
    if (version == null) {
      _showMessage('Actualiza el pedido para ver la información más reciente.');
      return;
    }
    final selection = await showDialog<OrderPaymentSelection>(
      context: context,
      builder: (_) =>
          _UpdatePaymentDialog(total: total, currency: order.currency),
    );
    if (selection == null || !mounted) return;

    setState(() => _isUpdatingPayment = true);
    try {
      await ref
          .read(ordersRepositoryProvider)
          .updateOrderPayment(
            orderId: order.id,
            expectedVersion: version,
            payment: selection,
          );
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(ordersHistoryViewModelProvider);
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'Actualizaste el pago.',
        type: AppToastType.success,
      );
    } on OrderCreationException catch (error) {
      if (error.failure == OrderCreationFailure.versionConflict) {
        ref.invalidate(orderDetailProvider(widget.orderId));
      }
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isUpdatingPayment = false);
    }
  }

  /// On a version conflict, reloads the order and retries once if it is still
  /// waiting for the merchant.
  Future<OrderDetail> _requestCancellation(String orderId, int version) async {
    final repository = ref.read(ordersRepositoryProvider);
    try {
      return await repository.cancelOrder(
        orderId: orderId,
        expectedVersion: version,
      );
    } on OrderCancellationException catch (error) {
      if (error.failure != OrderCancellationFailure.versionConflict) rethrow;
    }

    final latest = await repository.getOrderDetail(orderId: orderId);
    final latestVersion = latest.version;
    if (latestVersion == null ||
        !OrderStatusPresenter.canCancel(latest.status)) {
      throw const OrderCancellationException(
        OrderCancellationException.notCancelableMessage,
        failure: OrderCancellationFailure.notCancelable,
      );
    }
    return repository.cancelOrder(
      orderId: orderId,
      expectedVersion: latestVersion,
    );
  }

  Future<void> _refreshTracking() async {
    ref.invalidate(orderDetailProvider(widget.orderId));
    final order = await ref.read(orderDetailProvider(widget.orderId).future);
    if (!OrderStatusPresenter.canTrackCourier(
      order.status,
      fulfillmentType: order.fulfillmentType,
    )) {
      return;
    }
    ref.invalidate(courierLocationProvider(widget.orderId));
    ref.invalidate(orderTrackingUserLocationProvider(widget.orderId));
    final locationFuture = ref.read(
      courierLocationProvider(widget.orderId).future,
    );
    final userLocationFuture = ref.read(
      orderTrackingUserLocationProvider(widget.orderId).future,
    );
    try {
      await locationFuture;
    } catch (_) {
      // La tarjeta de ubicación muestra su propio error sin bloquear el pedido.
    }
    try {
      await userLocationFuture;
    } catch (_) {
      // El mapa mantiene el destino guardado cuando el GPS no está disponible.
    }
  }

  Future<Commerce?> _loadCommerceForOrder({
    required String merchantId,
    required String merchantName,
  }) async {
    final cachedCommerces = ref.read(catalogViewModelProvider).valueOrNull;
    if (cachedCommerces != null) {
      final cachedCommerce = _findCommerce(
        cachedCommerces,
        merchantId: merchantId,
        merchantName: merchantName,
      );
      if (cachedCommerce != null) return cachedCommerce;
    }

    final commerces = await ref.read(catalogRepositoryProvider).listCommerces();
    return _findCommerce(
      commerces,
      merchantId: merchantId,
      merchantName: merchantName,
    );
  }

  Commerce? _findCommerce(
    List<Commerce> commerces, {
    required String merchantId,
    required String merchantName,
  }) {
    if (merchantId.isNotEmpty) {
      for (final commerce in commerces) {
        if (_matchesMerchantId(commerce.id, merchantId)) {
          return commerce;
        }
      }
    }

    if (merchantName.isNotEmpty) {
      final normalizedName = _normalizeText(merchantName);
      for (final commerce in commerces) {
        if (_normalizeText(commerce.name) == normalizedName) {
          return commerce;
        }
      }
    }

    return null;
  }

  bool _matchesMerchantId(String commerceId, String merchantId) {
    if (commerceId.trim() == merchantId.trim()) return true;
    final commerceNumericId = int.tryParse(commerceId.trim());
    final merchantNumericId = int.tryParse(merchantId.trim());
    if (commerceNumericId == null || merchantNumericId == null) return false;
    return commerceNumericId == merchantNumericId;
  }

  String _normalizeText(String value) {
    var normalized = value.toLowerCase().trim();
    const replacements = <String, String>{
      'á': 'a',
      'à': 'a',
      'ä': 'a',
      'â': 'a',
      'é': 'e',
      'è': 'e',
      'ë': 'e',
      'ê': 'e',
      'í': 'i',
      'ì': 'i',
      'ï': 'i',
      'î': 'i',
      'ó': 'o',
      'ò': 'o',
      'ö': 'o',
      'ô': 'o',
      'ú': 'u',
      'ù': 'u',
      'ü': 'u',
      'û': 'u',
      'ñ': 'n',
    };

    replacements.forEach((from, to) {
      normalized = normalized.replaceAll(from, to);
    });
    return normalized.replaceAll(RegExp(r'\s+'), ' ');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    AppToast.show(context, message: message, type: AppToastType.error);
  }

  String? _addItemsUnavailableReason(OrderDetail order) {
    if (order.isCustom) {
      return 'Los pedidos libres no utilizan productos de catálogo.';
    }
    if (!OrderStatusPresenter.canAddItems(order.status)) {
      return 'Este pedido ya no permite agregar ítems.';
    }
    if (order.version == null) {
      return 'Actualiza el pedido para ver la información más reciente.';
    }
    final merchantId = order.merchantId?.trim() ?? '';
    final merchantName = order.merchantName?.trim() ?? '';
    if (merchantId.isEmpty && merchantName.isEmpty) {
      return 'No se pudo identificar el comercio de este pedido.';
    }
    return null;
  }

  String _resolveTrackingErrorMessage(Object error) {
    if (error is OrderHistoryException) {
      final message = error.message.trim();
      if (message.isNotEmpty) return message;
    }
    return 'No se pudo cargar el estado del pedido.';
  }

  Widget _buildLoadingState() {
    return const AppScrollableState(
      topSpacing: 140,
      child: CircularProgressIndicator(),
    );
  }

  CourierLocation? _latestCourierLocation(
    CourierLocation? initial,
    CourierLocation? realtime,
  ) {
    if (initial == null) return realtime;
    if (realtime == null) return initial;
    return realtime.capturedAt.isAfter(initial.capturedAt) ? realtime : initial;
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppScrollableState(
      topSpacing: 140,
      horizontalPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('tracking_retry_button'),
            onPressed: onRetry,
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

class _OrderTrackingContent extends StatelessWidget {
  const _OrderTrackingContent({
    required this.order,
    required this.courierLocation,
    required this.userLocation,
    required this.isCurrentUserLocation,
    required this.isCourierLocationLoading,
    required this.courierLocationError,
    required this.isUserLocationLoading,
    required this.userLocationError,
    required this.isOpeningCommerce,
    required this.isCanceling,
    required this.addItemsUnavailableReason,
    required this.onOpenCommerce,
    required this.onCancelOrder,
    required this.onRetryCourierLocation,
    required this.onRetryUserLocation,
    required this.isUpdatingPayment,
    required this.onUpdatePayment,
  });

  final OrderDetail order;
  final CourierLocation? courierLocation;
  final DeliveryLocation? userLocation;
  final bool isCurrentUserLocation;
  final bool isCourierLocationLoading;
  final Object? courierLocationError;
  final bool isUserLocationLoading;
  final Object? userLocationError;
  final bool isOpeningCommerce;
  final bool isCanceling;
  final String? addItemsUnavailableReason;
  final VoidCallback onOpenCommerce;
  final VoidCallback onCancelOrder;
  final VoidCallback onRetryCourierLocation;
  final VoidCallback onRetryUserLocation;
  final bool isUpdatingPayment;
  final VoidCallback onUpdatePayment;

  String _money(double amount) =>
      CurrencyFormatter.format(amount, order.currency);

  @override
  Widget build(BuildContext context) {
    final payment = OrderPaymentPresenter.summary(
      method: order.paymentMethod,
      cashAmount: order.cashAmount,
      changeDue: order.changeDue,
      status: order.paymentStatus,
      currency: order.currency,
    );
    final isService = order.isServiceOrder;
    // A service order keeps the address where the professional goes.
    final showsAddress =
        order.fulfillmentType.requiresAddress ||
        order.isServiceAtCustomerAddress;
    final timelineStatuses = OrderStatusPresenter.timelineStatusesFor(
      order.fulfillmentType,
      isService: isService,
    );
    final timelineIndex = OrderStatusPresenter.timelineIndex(
      order.status,
      fulfillmentType: order.fulfillmentType,
      isService: isService,
    );
    final statusPresentation = OrderStatusPresenter.presentation(
      order.status,
      fulfillmentType: order.fulfillmentType,
      isService: isService,
    );

    return ListView(
      key: const ValueKey('order_tracking_content'),
      padding: AppInsets.listPage,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Card(
          child: Padding(
            padding: AppInsets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Estado del pedido',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    OrderStatusChip(
                      status: order.status,
                      fulfillmentType: order.fulfillmentType,
                      isService: isService,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  statusPresentation.message,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                if (order.merchantName != null &&
                    order.merchantName!.isNotEmpty)
                  _InfoLine(
                    label: order.isCustom ? 'Origen' : 'Comercio',
                    value: order.merchantName!,
                  ),
                _InfoLine(
                  label: 'Modalidad',
                  value: orderModalityLabel(
                    order.fulfillmentType,
                    isServiceOrder: isService,
                    atCustomerAddress: order.isServiceAtCustomerAddress,
                  ),
                ),
                if (showsAddress &&
                    order.address != null &&
                    order.address!.isNotEmpty)
                  _InfoLine(
                    label: 'Dirección',
                    value: _friendlyAddress(order.address!),
                  ),
                if (order.createdAt != null)
                  _InfoLine(
                    label: 'Creado',
                    value: _formatDate(order.createdAt!),
                  ),
                // Services have no ETA: the merchant agrees the time by phone.
                if (order.estimatedDeliveryAt != null && !isService)
                  _InfoLine(
                    label: order.fulfillmentType.requiresAddress
                        ? 'Entrega estimada'
                        : 'Pedido disponible',
                    value: formatEstimatedDeliveryAt(
                      order.estimatedDeliveryAt!,
                    ),
                  ),
                if (showsAddress &&
                    (order.addressReference?.trim().isNotEmpty ?? false))
                  _InfoLine(
                    label: 'Referencia',
                    value: order.addressReference!.trim(),
                  ),
                if (order.contactPhone?.trim().isNotEmpty ?? false)
                  _InfoLine(
                    label: 'Contacto',
                    value: order.contactPhone!.trim(),
                  ),
                if (order.notes != null && order.notes!.isNotEmpty)
                  _InfoLine(label: 'Notas', value: order.notes!),
                if (order.isCustom && order.customRequest != null) ...[
                  _InfoLine(
                    label: 'Producto solicitado',
                    value: order.customRequest!.productDescription,
                  ),
                  _InfoLine(
                    label: 'Precio',
                    value: order.isPriceConfirmed
                        ? 'Confirmado'
                        : 'Pendiente de confirmación',
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: AppInsets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Seguimiento',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (OrderStatusPresenter.normalize(order.status) == 'CANCELLED')
                  Text(
                    'El pedido fue cancelado.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  )
                else
                  _TrackingTimeline(
                    statuses: timelineStatuses,
                    currentIndex: timelineIndex,
                    fulfillmentType: order.fulfillmentType,
                    isService: isService,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: AppInsets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Resumen', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                if (order.isCustom && order.customRequest != null)
                  Text(order.customRequest!.productDescription)
                else
                  // One row per stored line: the same product can appear
                  // twice at different historical prices (H07).
                  for (final (index, item) in order.items.indexed)
                    Padding(
                      key: ValueKey(
                        'tracking_line_${item.lineId ?? '${index + 1}'}',
                      ),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${item.quantity} x ${item.productName}'),
                                if (item.unitPrice != null)
                                  Text(
                                    '${_money(item.unitPrice!)} c/u',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (item.lineTotal != null)
                            Flexible(
                              child: Text(
                                _money(item.lineTotal!),
                                textAlign: TextAlign.end,
                              ),
                            ),
                        ],
                      ),
                    ),
                if (!order.isCustom &&
                    order.subtotal != null &&
                    order.deliveryFee != null) ...[
                  const Divider(height: 20),
                  _InfoLine(label: 'Subtotal', value: _money(order.subtotal!)),
                  _InfoLine(label: 'Envío', value: _money(order.deliveryFee!)),
                ],
                if (order.isCustom && order.estimatedDeliveryCost != null) ...[
                  const SizedBox(height: 8),
                  _InfoLine(
                    label: 'Costo estimado de entrega',
                    value: _money(order.estimatedDeliveryCost!),
                  ),
                ],
                const Divider(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    order.totalAmount == null
                        ? (order.isCustom
                              ? 'Total: pendiente de confirmación'
                              : 'Total: -')
                        : 'Total: ${_money(order.totalAmount!)}',
                    key: const ValueKey('tracking_total'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (payment != null) ...[
                  const SizedBox(height: 8),
                  _InfoLine(label: 'Pago', value: payment),
                ],
              ],
            ),
          ),
        ),
        if (order.paymentStatus?.requiresCustomerAction ?? false) ...[
          const SizedBox(height: 12),
          _PaymentPendingCard(
            order: order,
            isUpdating: isUpdatingPayment,
            onUpdate: onUpdatePayment,
          ),
        ],
        const SizedBox(height: 12),
        OperationalMessageHistoryCard(orderId: order.id),
        const SizedBox(height: 12),
        if (OrderStatusPresenter.isSearchingCourier(
          order.status,
          fulfillmentType: order.fulfillmentType,
        )) ...[
          const _CourierSearchCard(),
          const SizedBox(height: 12),
        ] else if (OrderStatusPresenter.canTrackCourier(
          order.status,
          fulfillmentType: order.fulfillmentType,
        )) ...[
          _CourierLocationCard(
            location: courierLocation,
            userLocation: userLocation,
            isCurrentUserLocation: isCurrentUserLocation,
            isLoading: isCourierLocationLoading,
            error: courierLocationError,
            isUserLocationLoading: isUserLocationLoading,
            userLocationError: userLocationError,
            onRetry: onRetryCourierLocation,
            onRetryUserLocation: onRetryUserLocation,
          ),
          const SizedBox(height: 12),
        ],
        if (!order.isCustom)
          FilledButton.icon(
            key: const ValueKey('tracking_add_products_button'),
            onPressed: isOpeningCommerce || addItemsUnavailableReason != null
                ? null
                : onOpenCommerce,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            icon: isOpeningCommerce
                ? SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  )
                : const Icon(Icons.add_shopping_cart_rounded),
            label: const Text(
              'Agregar más ítems de este comercio',
              textAlign: TextAlign.center,
            ),
          ),
        if (!order.isCustom && addItemsUnavailableReason != null) ...[
          const SizedBox(height: 8),
          Text(
            addItemsUnavailableReason!,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (OrderStatusPresenter.canCancel(order.status)) ...[
          const SizedBox(height: 12),
          _CancelOrderButton(
            isCanceling: isCanceling,
            onPressed: onCancelOrder,
          ),
        ],
      ],
    );
  }

  String _formatDate(DateTime date) {
    final localDate = toBusinessTime(date);
    final day = localDate.day.toString().padLeft(2, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    final year = localDate.year.toString();
    final hour = localDate.hour.toString().padLeft(2, '0');
    final minute = localDate.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  String _friendlyAddress(String address) {
    if (address.trimLeft().toUpperCase().startsWith('GPS ')) {
      return 'Ubicación indicada en el mapa';
    }
    return address;
  }
}

class _UpdatePaymentDialog extends StatefulWidget {
  const _UpdatePaymentDialog({required this.total, required this.currency});

  final double? total;
  final String? currency;

  @override
  State<_UpdatePaymentDialog> createState() => _UpdatePaymentDialogState();
}

class _UpdatePaymentDialogState extends State<_UpdatePaymentDialog> {
  final TextEditingController _cashController = TextEditingController();
  OrderPaymentMethod _method = OrderPaymentMethod.cash;
  String? _error;

  @override
  void dispose() {
    _cashController.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_method == OrderPaymentMethod.transfer) {
      Navigator.of(
        context,
      ).pop(const OrderPaymentSelection(method: OrderPaymentMethod.transfer));
      return;
    }
    final amount = num.tryParse(_cashController.text.trim());
    final total = widget.total;
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Ingresa un monto válido.');
      return;
    }
    if (total != null && amount < total) {
      setState(
        () => _error =
            'El monto tiene que cubrir el total de '
            '${CurrencyFormatter.format(total, widget.currency)}.',
      );
      return;
    }
    Navigator.of(context).pop(
      OrderPaymentSelection(
        method: OrderPaymentMethod.cash,
        cashAmount: amount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('tracking_update_payment_dialog'),
      title: const Text('Actualizar pago'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final option in OrderPaymentMethod.values)
                ChoiceChip(
                  key: ValueKey('tracking_payment_${option.name}'),
                  label: Text(option.label),
                  selected: _method == option,
                  onSelected: (_) => setState(() {
                    _method = option;
                    _error = null;
                  }),
                ),
            ],
          ),
          if (_method == OrderPaymentMethod.cash)
            TextField(
              key: const ValueKey('tracking_cash_amount'),
              controller: _cashController,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: InputDecoration(
                labelText: '¿Con cuánto pagás?',
                errorText: _error,
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Elegir transferencia no confirma el pago: el comercio te '
                'indicará cómo realizarla.',
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          key: const ValueKey('tracking_confirm_payment_button'),
          onPressed: _confirm,
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}

/// The total grew above the declared cash: the courier cannot pick up (or
/// hand over, for pickup) until the customer updates the payment (H08).
class _PaymentPendingCard extends StatelessWidget {
  const _PaymentPendingCard({
    required this.order,
    required this.isUpdating,
    required this.onUpdate,
  });

  final OrderDetail order;
  final bool isUpdating;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = order.totalAmount;
    return Card(
      key: const ValueKey('tracking_payment_pending'),
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Actualiza tu efectivo', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              total == null
                  ? 'El total cambió y el efectivo que indicaste ya no alcanza.'
                  : 'El total ahora es '
                        '${CurrencyFormatter.format(total, order.currency)} y '
                        'el efectivo que indicaste no alcanza. El pedido no '
                        'avanza hasta que lo actualices.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('tracking_update_payment_button'),
              onPressed: isUpdating ? null : onUpdate,
              child: isUpdating
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Actualizar pago'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CancelOrderButton extends StatelessWidget {
  const _CancelOrderButton({
    required this.isCanceling,
    required this.onPressed,
  });

  final bool isCanceling;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return OutlinedButton.icon(
      key: const ValueKey('tracking_cancel_order_button'),
      onPressed: isCanceling ? null : onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: errorColor,
        side: BorderSide(color: errorColor),
        minimumSize: const Size.fromHeight(48),
      ),
      icon: isCanceling
          ? SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: errorColor,
              ),
            )
          : const Icon(Icons.close_rounded),
      label: const Text('Cancelar pedido'),
    );
  }
}

class _CourierSearchCard extends StatelessWidget {
  const _CourierSearchCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('courier_search_card'),
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Buscando repartidor',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'La búsqueda continúa automáticamente hasta que un repartidor acepte. No necesitas hacer nada.',
                    style: theme.textTheme.bodyMedium,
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

class _CourierLocationCard extends StatelessWidget {
  const _CourierLocationCard({
    required this.location,
    required this.userLocation,
    required this.isCurrentUserLocation,
    required this.isLoading,
    required this.error,
    required this.isUserLocationLoading,
    required this.userLocationError,
    required this.onRetry,
    required this.onRetryUserLocation,
  });

  final CourierLocation? location;
  final DeliveryLocation? userLocation;
  final bool isCurrentUserLocation;
  final bool isLoading;
  final Object? error;
  final bool isUserLocationLoading;
  final Object? userLocationError;
  final VoidCallback onRetry;
  final VoidCallback onRetryUserLocation;

  @override
  Widget build(BuildContext context) {
    final location = this.location;
    return Card(
      key: const ValueKey('courier_location_card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.delivery_dining_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ubicación del repartidor',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (location != null) ...[
              CourierLocationMap(
                location: location,
                userLocation: userLocation,
              ),
              const SizedBox(height: 8),
              if (userLocation != null)
                _InfoLine(
                  label: isCurrentUserLocation
                      ? 'Mi ubicación'
                      : 'Punto de entrega',
                  value: 'Visible en el mapa',
                ),
              if (!isCurrentUserLocation && isUserLocationLoading)
                const _UserLocationLoading()
              else if (!isCurrentUserLocation && userLocationError != null)
                _UserLocationError(onRetry: onRetryUserLocation),
              _InfoLine(
                label: 'Última actualización',
                value: _formatLocationDate(location.capturedAt),
              ),
            ] else if (isLoading)
              const Row(
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Consultando ubicación del repartidor...'),
                  ),
                ],
              )
            else if (error != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('No se pudo obtener la ubicación del repartidor.'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('courier_location_retry_button'),
                    onPressed: onRetry,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text(
                      'Reintentar ubicación',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              )
            else
              const Text(
                'El repartidor todavía no compartió una ubicación reciente.',
              ),
          ],
        ),
      ),
    );
  }
}

class _UserLocationLoading extends StatelessWidget {
  const _UserLocationLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 8),
          Expanded(child: Text('Obteniendo mi ubicación...')),
        ],
      ),
    );
  }
}

class _UserLocationError extends StatelessWidget {
  const _UserLocationError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          const Expanded(child: Text('No se pudo obtener mi ubicación.')),
          TextButton.icon(
            key: const ValueKey('user_location_retry_button'),
            onPressed: onRetry,
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

String _formatLocationDate(DateTime date) {
  final localDate = toBusinessTime(date);
  final day = localDate.day.toString().padLeft(2, '0');
  final month = localDate.month.toString().padLeft(2, '0');
  final year = localDate.year.toString();
  final hour = localDate.hour.toString().padLeft(2, '0');
  final minute = localDate.minute.toString().padLeft(2, '0');
  final second = localDate.second.toString().padLeft(2, '0');
  return '$day/$month/$year $hour:$minute:$second';
}

class _TrackingTimeline extends StatelessWidget {
  const _TrackingTimeline({
    required this.statuses,
    required this.currentIndex,
    required this.fulfillmentType,
    required this.isService,
  });

  final List<String> statuses;
  final int currentIndex;
  final OrderFulfillmentType fulfillmentType;
  final bool isService;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < statuses.length; i++)
          _TimelineStep(
            label: OrderStatusPresenter.label(
              statuses[i],
              fulfillmentType: fulfillmentType,
              isService: isService,
            ),
            isDone: currentIndex >= i,
            isCurrent: currentIndex == i,
            isLast: i == statuses.length - 1,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.label,
    required this.isDone,
    required this.isCurrent,
    required this.isLast,
  });

  final String label;
  final bool isDone;
  final bool isCurrent;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeColor = colorScheme.primary;
    final inactiveColor = colorScheme.outline;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Icon(
              isDone ? Icons.check_circle : Icons.radio_button_unchecked,
              size: isCurrent ? 22 : 20,
              color: isDone ? activeColor : inactiveColor,
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 24,
                color: isDone ? activeColor : inactiveColor,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              label,
              style: isCurrent
                  ? Theme.of(context).textTheme.titleSmall
                  : Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
