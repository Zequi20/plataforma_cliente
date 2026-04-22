import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/repositories/catalog_repository.dart';
import '../../../catalog/presentation/pages/commerce_page.dart';
import '../../../catalog/presentation/viewmodels/catalog_viewmodel.dart';
import '../../domain/entities/delivery_location.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/repositories/orders_repository.dart';
import '../realtime/orders_realtime_service.dart';
import '../utils/order_status_presenter.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../widgets/order_status_chip.dart';

class OrderTrackingPage extends ConsumerStatefulWidget {
  const OrderTrackingPage({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderTrackingPage> createState() => _OrderTrackingPageState();
}

class _OrderTrackingPageState extends ConsumerState<OrderTrackingPage> {
  late final OrdersRealtimeService _realtime;
  bool _isNavigatingToCommerce = false;

  @override
  void initState() {
    super.initState();
    _realtime = ref.read(ordersRealtimeServiceProvider);
    _realtime.watchOrder(widget.orderId);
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

    return Scaffold(
      appBar: AppBar(title: Text('Pedido #${widget.orderId}')),
      body: AppGradientSurface(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(orderDetailProvider(widget.orderId));
            await ref.read(orderDetailProvider(widget.orderId).future);
          },
          child: detailState.when(
            loading: _buildLoadingState,
            error: (error, _) => _ErrorState(
              message: _resolveTrackingErrorMessage(error),
              onRetry: () {
                ref.invalidate(orderDetailProvider(widget.orderId));
              },
            ),
            data: (order) => _OrderTrackingContent(
              order: order,
              isOpeningCommerce: _isNavigatingToCommerce,
              addItemsUnavailableReason: _addItemsUnavailableReason(order),
              onOpenCommerce: () => _openCommerce(order),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCommerce(OrderDetail order) async {
    if (_isNavigatingToCommerce) return;
    if (!OrderStatusPresenter.canAddItems(order.status)) {
      _showMessage('Este pedido ya no permite agregar ítems.');
      return;
    }
    if (order.version == null) {
      _showMessage('No se pudo obtener la versión actual del pedido.');
      return;
    }

    final merchantId = order.merchantId?.trim() ?? '';
    final merchantName = order.merchantName?.trim() ?? '';
    if (merchantId.isEmpty && merchantName.isEmpty) {
      _showMessage('No se pudo identificar el comercio de este pedido.');
      return;
    }

    setState(() {
      _isNavigatingToCommerce = true;
    });

    try {
      final commerces = await _loadCommerces();
      if (!mounted) return;

      final commerce = _findCommerce(
        commerces,
        merchantId: merchantId,
        merchantName: merchantName,
      );
      if (commerce == null) {
        _showMessage('No encontramos el comercio para este pedido.');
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
          : 'No se pudo abrir el comercio.';
      _showMessage(message.isEmpty ? 'No se pudo abrir el comercio.' : message);
    } finally {
      if (mounted) {
        setState(() {
          _isNavigatingToCommerce = false;
        });
      }
    }
  }

  Future<List<Commerce>> _loadCommerces() async {
    final cachedCommerces = ref.read(catalogViewModelProvider).valueOrNull;
    if (cachedCommerces != null && cachedCommerces.isNotEmpty) {
      return cachedCommerces;
    }
    return ref.read(catalogRepositoryProvider).listCommerces();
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String? _addItemsUnavailableReason(OrderDetail order) {
    if (!OrderStatusPresenter.canAddItems(order.status)) {
      return 'Este pedido ya no permite agregar ítems.';
    }
    if (order.version == null) {
      return 'No se pudo obtener la versión actual del pedido.';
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
    required this.isOpeningCommerce,
    required this.addItemsUnavailableReason,
    required this.onOpenCommerce,
  });

  final OrderDetail order;
  final bool isOpeningCommerce;
  final String? addItemsUnavailableReason;
  final VoidCallback onOpenCommerce;

  @override
  Widget build(BuildContext context) {
    final timelineStatuses = OrderStatusPresenter.timelineStatusesFor(
      order.fulfillmentType,
    );
    final timelineIndex = OrderStatusPresenter.timelineIndex(
      order.status,
      fulfillmentType: order.fulfillmentType,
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Estado del pedido',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    OrderStatusChip(status: order.status),
                  ],
                ),
                const SizedBox(height: 8),
                if (order.merchantName != null &&
                    order.merchantName!.isNotEmpty)
                  _InfoLine(label: 'Comercio', value: order.merchantName!),
                _InfoLine(
                  label: 'Modalidad',
                  value: order.fulfillmentType.label,
                ),
                if (order.fulfillmentType.requiresAddress &&
                    order.address != null &&
                    order.address!.isNotEmpty)
                  _InfoLine(label: 'Dirección', value: order.address!),
                if (order.deliveryLocation != null)
                  _InfoLine(
                    label: 'Coordenadas',
                    value: _formatCoordinates(order.deliveryLocation!),
                  ),
                if (order.createdAt != null)
                  _InfoLine(
                    label: 'Creado',
                    value: _formatDate(order.createdAt!),
                  ),
                if (order.notes != null && order.notes!.isNotEmpty)
                  _InfoLine(label: 'Notas', value: order.notes!),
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
                for (final item in order.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('${item.quantity} x ${item.productName}'),
                        ),
                        if (item.lineTotal != null)
                          Text(
                            CurrencyFormatter.formatGuarani(item.lineTotal!),
                          ),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    order.totalAmount == null
                        ? 'Total: -'
                        : 'Total: ${CurrencyFormatter.formatGuarani(order.totalAmount!)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('tracking_add_products_button'),
          onPressed: isOpeningCommerce || addItemsUnavailableReason != null
              ? null
              : onOpenCommerce,
          icon: isOpeningCommerce
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Icon(Icons.add_shopping_cart_rounded),
          label: const Text('Agregar más ítems de este comercio'),
        ),
        if (addItemsUnavailableReason != null) ...[
          const SizedBox(height: 8),
          Text(
            addItemsUnavailableReason!,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  String _formatDate(DateTime date) {
    final localDate = date.toLocal();
    final day = localDate.day.toString().padLeft(2, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    final year = localDate.year.toString();
    final hour = localDate.hour.toString().padLeft(2, '0');
    final minute = localDate.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  String _formatCoordinates(DeliveryLocation location) {
    final base =
        '${location.latitude.toStringAsFixed(6)}, '
        '${location.longitude.toStringAsFixed(6)}';
    final accuracy = location.accuracyMeters;
    if (accuracy != null && accuracy.isFinite && accuracy > 0) {
      return '$base (±${accuracy.toStringAsFixed(0)} m)';
    }
    return base;
  }
}

class _TrackingTimeline extends StatelessWidget {
  const _TrackingTimeline({required this.statuses, required this.currentIndex});

  final List<String> statuses;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < statuses.length; i++)
          _TimelineStep(
            label: OrderStatusPresenter.label(statuses[i]),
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
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Text(
            label,
            style: isCurrent
                ? Theme.of(context).textTheme.titleSmall
                : Theme.of(context).textTheme.bodyMedium,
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
      padding: const EdgeInsets.only(bottom: 6),
      child: Text('$label: $value'),
    );
  }
}
