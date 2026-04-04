import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/order_detail.dart';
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
            data: (order) => _OrderTrackingContent(order: order),
          ),
        ),
      ),
    );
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
  const _OrderTrackingContent({required this.order});

  final OrderDetail order;

  @override
  Widget build(BuildContext context) {
    final timelineIndex = OrderStatusPresenter.timelineIndex(order.status);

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
                if (order.address != null && order.address!.isNotEmpty)
                  _InfoLine(label: 'Dirección', value: order.address!),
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
                  _TrackingTimeline(currentIndex: timelineIndex),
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
                const Divider(),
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
}

class _TrackingTimeline extends StatelessWidget {
  const _TrackingTimeline({required this.currentIndex});

  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final statuses = OrderStatusPresenter.timelineStatuses;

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
