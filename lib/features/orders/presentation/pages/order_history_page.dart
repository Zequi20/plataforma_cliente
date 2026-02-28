import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_summary.dart';
import '../viewmodels/orders_history_viewmodel.dart';

class OrderHistoryPage extends ConsumerWidget {
  const OrderHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersState = ref.watch(ordersHistoryViewModelProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pedidos')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(ordersHistoryViewModelProvider.notifier).refresh(),
          child: ordersState.when(
            loading: _buildLoadingList,
            error: (_, _) => _buildMessageList(
              context,
              'No se pudo cargar el historial de pedidos.',
            ),
            data: (orders) {
              if (orders.isEmpty) {
                return _buildMessageList(context, 'Aun no hay pedidos.');
              }

              return ListView.separated(
                key: const ValueKey('orders_history_list'),
                padding: const EdgeInsets.all(16),
                itemCount: orders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final order = orders[index];
                  return Card(
                    child: ListTile(
                      key: ValueKey('order_history_item_${order.id}'),
                      title: Text('Pedido #${order.id}'),
                      subtitle: Text(_summarySubtitle(order)),
                      trailing: _StatusChip(status: order.status),
                      onTap: () =>
                          _showOrderDetailModal(context, orderId: order.id),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingList() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 96),
        Center(child: CircularProgressIndicator()),
      ],
    );
  }

  Widget _buildMessageList(BuildContext context, String message) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 96),
        Center(
          child: Text(message, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    );
  }

  String _summarySubtitle(OrderSummary order) {
    final values = <String>[
      '${order.itemsCount} item${order.itemsCount == 1 ? '' : 's'}',
    ];

    final totalAmount = order.totalAmount;
    if (totalAmount != null) {
      values.add(CurrencyFormatter.formatGuarani(totalAmount));
    }

    final createdAt = order.createdAt;
    if (createdAt != null) {
      values.add(_formatDate(createdAt));
    }

    return values.join(' • ');
  }

  Future<void> _showOrderDetailModal(
    BuildContext context, {
    required String orderId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return Consumer(
          builder: (context, ref, _) {
            final detailState = ref.watch(orderDetailProvider(orderId));

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: detailState.when(
                  loading: () => const SizedBox(
                    height: 220,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, _) => const SizedBox(
                    height: 220,
                    child: Center(
                      child: Text(
                        'No se pudo cargar el detalle de este pedido.',
                      ),
                    ),
                  ),
                  data: _OrderDetailContent.new,
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatDate(DateTime date) {
    final d = date.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final year = d.year.toString();
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Chip(label: Text(_labelForStatus(status)));
  }

  String _labelForStatus(String rawStatus) {
    switch (rawStatus.trim().toUpperCase()) {
      case 'CREATED':
        return 'Creado';
      case 'CONFIRMED':
        return 'Confirmado';
      case 'ASSIGNED':
        return 'Asignado';
      case 'IN_TRANSIT':
      case 'INTRANSIT':
        return 'En camino';
      case 'DELIVERED':
        return 'Entregado';
      case 'CANCELLED':
      case 'CANCELED':
        return 'Cancelado';
      default:
        return rawStatus;
    }
  }
}

class _OrderDetailContent extends StatelessWidget {
  const _OrderDetailContent(this.order);

  final OrderDetail order;

  @override
  Widget build(BuildContext context) {
    final totalAmount = order.totalAmount;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Detalle del pedido #${order.id}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              _StatusChip(status: order.status),
            ],
          ),
          const SizedBox(height: 12),
          if (order.merchantName != null && order.merchantName!.isNotEmpty)
            _DetailLine(label: 'Comercio', value: order.merchantName!),
          if (order.address != null && order.address!.isNotEmpty)
            _DetailLine(label: 'Direccion', value: order.address!),
          if (order.notes != null && order.notes!.isNotEmpty)
            _DetailLine(label: 'Notas', value: order.notes!),
          if (order.createdAt != null)
            _DetailLine(label: 'Fecha', value: _formatDate(order.createdAt!)),
          const SizedBox(height: 12),
          Text('Productos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final item in order.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${item.quantity} x ${item.productName}'),
                  ),
                  if (item.lineTotal != null)
                    Text(CurrencyFormatter.formatGuarani(item.lineTotal!)),
                ],
              ),
            ),
          const Divider(),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              totalAmount == null
                  ? 'Total: -'
                  : 'Total: ${CurrencyFormatter.formatGuarani(totalAmount)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final d = date.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final year = d.year.toString();
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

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
