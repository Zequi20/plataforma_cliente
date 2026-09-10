import 'package:flutter/material.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/estimated_delivery_formatter.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../models/order_checkout_result.dart';
import '../utils/order_status_presenter.dart';
import 'order_tracking_page.dart';

class OrderConfirmationPage extends StatelessWidget {
  const OrderConfirmationPage({super.key, required this.order});

  final OrderConfirmationData order;

  Future<void> _openTracking(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OrderTrackingPage(orderId: order.orderId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmación')),
      body: AppGradientSurface(
        child: ListView(
          key: const ValueKey('order_confirmation_content'),
          padding: AppInsets.listPage,
          children: <Widget>[
            const _SuccessHeader(),
            const SizedBox(height: AppSpacing.xl),
            _OrderHeadlineCard(order: order),
            const SizedBox(height: AppSpacing.md),
            _ItemsCard(order: order),
            const SizedBox(height: AppSpacing.md),
            _FulfillmentCard(order: order),
            const SizedBox(height: AppSpacing.md),
            _StatusCard(order: order),
          ],
        ),
      ),
      bottomNavigationBar: AppBottomActionBar(
        leading: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Pedido', style: Theme.of(context).textTheme.bodySmall),
            Text(
              '#${order.orderId}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
        trailing: FilledButton.icon(
          key: const ValueKey('order_confirmation_tracking_button'),
          onPressed: () => _openTracking(context),
          icon: const Icon(Icons.route_rounded),
          label: const Text('Ver seguimiento del pedido'),
        ),
      ),
    );
  }
}

class _SuccessHeader extends StatelessWidget {
  const _SuccessHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      header: true,
      label: 'Pedido realizado correctamente',
      child: Column(
        children: <Widget>[
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_rounded,
              size: 40,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Pedido realizado correctamente',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Tu pedido fue registrado con éxito.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderHeadlineCard extends StatelessWidget {
  const _OrderHeadlineCard({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Número de pedido', style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.xs),
            SelectableText(
              'Pedido #${order.orderId}',
              key: const ValueKey('order_confirmation_order_id'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Text('Total', style: theme.textTheme.titleMedium),
                ),
                const SizedBox(width: AppSpacing.md),
                Flexible(
                  child: Text(
                    _formatAmount(order.totalAmount, order.currency),
                    key: const ValueKey('order_confirmation_total'),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Productos', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            for (var index = 0; index < order.items.length; index++) ...[
              _ItemRow(item: order.items[index], currency: order.currency),
              if (index < order.items.length - 1) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(),
                const SizedBox(height: AppSpacing.md),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.currency});

  final OrderConfirmationItem item;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          constraints: const BoxConstraints(minWidth: 38),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadii.small),
          ),
          child: Text(
            '${item.quantity} ×',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            item.name,
            key: ValueKey<String>('order_confirmation_item_${item.name}'),
            style: theme.textTheme.bodyLarge,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          _formatAmount(item.lineTotal, currency),
          style: theme.textTheme.titleSmall,
        ),
      ],
    );
  }
}

class _FulfillmentCard extends StatelessWidget {
  const _FulfillmentCard({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDelivery = order.fulfillmentType.requiresAddress;
    final address = _nonEmpty(order.address);
    final notes = _nonEmpty(order.notes);
    final estimatedDeliveryAt = order.estimatedDeliveryAt;
    final estimatedMinutes = order.estimatedDeliveryMinutes;

    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadii.small),
                  ),
                  child: Icon(
                    isDelivery
                        ? Icons.delivery_dining_rounded
                        : Icons.storefront_rounded,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Modalidad', style: theme.textTheme.bodySmall),
                      Text(
                        order.fulfillmentType.label,
                        key: const ValueKey(
                          'order_confirmation_fulfillment_type',
                        ),
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _DetailRow(
              icon: Icons.store_mall_directory_outlined,
              label: 'Comercio',
              value: order.merchantName,
            ),
            if (isDelivery && address != null) ...[
              const SizedBox(height: AppSpacing.md),
              _DetailRow(
                icon: Icons.location_on_outlined,
                label: 'Dirección de entrega',
                value: address,
              ),
            ],
            if (estimatedDeliveryAt != null) ...[
              const SizedBox(height: AppSpacing.md),
              _DetailRow(
                icon: Icons.schedule_rounded,
                label: isDelivery ? 'Entrega estimada' : 'Pedido disponible',
                value: formatEstimatedDeliveryAt(estimatedDeliveryAt),
              ),
            ] else if (isDelivery &&
                estimatedMinutes != null &&
                estimatedMinutes > 0) ...[
              const SizedBox(height: AppSpacing.md),
              _DetailRow(
                icon: Icons.schedule_rounded,
                label: 'Tiempo estimado',
                value: '~$estimatedMinutes min',
              ),
            ],
            if (!isDelivery) ...[
              const SizedBox(height: AppSpacing.md),
              _DetailRow(
                icon: Icons.shopping_bag_outlined,
                label: 'Retiro',
                value: 'Retira tu pedido en ${order.merchantName}.',
              ),
            ],
            if (notes != null) ...[
              const SizedBox(height: AppSpacing.md),
              _DetailRow(
                icon: Icons.notes_rounded,
                label: 'Indicaciones',
                value: notes,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presentation = OrderStatusPresenter.presentation(
      order.status,
      fulfillmentType: order.fulfillmentType,
    );
    return Card(
      child: Padding(
        padding: AppInsets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.receipt_long_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Estado', style: theme.textTheme.bodySmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    presentation.label,
                    key: const ValueKey('order_confirmation_status'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(presentation.message, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: theme.textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

String? _nonEmpty(String? value) {
  final normalized = value?.trim();
  if (normalized == null || normalized.isEmpty) return null;
  return normalized;
}

String _formatAmount(double amount, String currency) {
  if (currency.trim().toUpperCase() == 'PYG') {
    return CurrencyFormatter.formatGuarani(amount);
  }
  final hasFraction = amount != amount.truncateToDouble();
  return '${currency.trim().toUpperCase()} '
      '${amount.toStringAsFixed(hasFraction ? 2 : 0)}';
}
