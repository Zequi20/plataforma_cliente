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
import '../utils/order_payment_presenter.dart';

class OrderConfirmationPage extends StatelessWidget {
  const OrderConfirmationPage({super.key, required this.order});

  final OrderConfirmationData order;

  Future<void> _openTracking(BuildContext context) {
    if (OrderStatusPresenter.normalize(order.status) == 'DELIVERED' &&
        Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return Future<void>.value();
    }
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OrderTrackingPage(orderId: order.orderId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDelivered =
        OrderStatusPresenter.normalize(order.status) == 'DELIVERED';
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmación')),
      body: AppGradientSurface(
        child: ListView(
          key: const ValueKey('order_confirmation_content'),
          padding: AppInsets.listPage,
          children: <Widget>[_OrderTicket(order: order)],
        ),
      ),
      bottomNavigationBar: AppBottomActionBar(
        leading: SizedBox.shrink(),
        trailing: FilledButton.icon(
          key: const ValueKey('order_confirmation_tracking_button'),
          onPressed: () => _openTracking(context),
          icon: const Icon(Icons.route_rounded),
          label: Text(
            isDelivered
                ? 'Volver al seguimiento'
                : 'Ver seguimiento del pedido',
          ),
        ),
      ),
    );
  }
}

class _OrderTicket extends StatelessWidget {
  const _OrderTicket({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      key: const ValueKey('order_confirmation_ticket'),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      shadowColor: colorScheme.shadow.withValues(alpha: 0.12),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Column(
        children: <Widget>[
          Container(height: 6, color: colorScheme.primary),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 30),
            child: Column(
              children: <Widget>[
                _SuccessHeader(
                  isDelivered:
                      OrderStatusPresenter.normalize(order.status) ==
                      'DELIVERED',
                  isService: order.isServiceOrder,
                ),
                const _TicketDivider(),
                _OrderHeadlineSection(order: order),
                const _TicketDivider(),
                _ItemsSection(order: order),
                const _TicketDivider(),
                _FulfillmentSection(order: order),
                const _TicketDivider(),
                _StatusSection(order: order),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SuccessHeader extends StatelessWidget {
  const _SuccessHeader({required this.isDelivered, required this.isService});

  final bool isDelivered;
  final bool isService;

  String get _headline {
    if (!isDelivered) return 'Pedido realizado correctamente';
    return isService ? 'Servicio realizado' : 'Pedido entregado correctamente';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      header: true,
      label: _headline,
      child: Column(
        children: <Widget>[
          Text(
            'RESUMEN DE PEDIDO',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              shape: BoxShape.circle,
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Icon(
              Icons.check_rounded,
              size: 54,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            _headline,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            isDelivered
                ? 'Gracias por confiar en nosotros. ¡Que lo disfrutes!'
                : isService
                ? 'El comercio te contactará para coordinar el servicio.'
                : 'Tu pedido fue registrado con éxito.',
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

class _OrderHeadlineSection extends StatelessWidget {
  const _OrderHeadlineSection({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Número de pedido',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          'Pedido #${order.orderId}',
          key: const ValueKey('order_confirmation_order_id'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.lg),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(AppRadii.medium),
          ),
          child: Row(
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
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TicketDivider extends StatelessWidget {
  const _TicketDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: CustomPaint(
        painter: _DashedLinePainter(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        child: const SizedBox(width: double.infinity, height: 1),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    const dashWidth = 7.0;
    const dashGap = 6.0;
    for (var startX = 0.0; startX < size.width; startX += dashWidth + dashGap) {
      canvas.drawLine(
        Offset(startX, size.height / 2),
        Offset((startX + dashWidth).clamp(0, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _ItemsSection extends StatelessWidget {
  const _ItemsSection({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(
              Icons.receipt_long_outlined,
              size: 20,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text('Detalle', style: theme.textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        for (var index = 0; index < order.items.length; index++) ...[
          _ItemRow(item: order.items[index], currency: order.currency),
          if (index < order.items.length - 1) ...[
            const SizedBox(height: AppSpacing.md),
            Divider(color: theme.colorScheme.outlineVariant),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
        if (order.subtotal != null && order.deliveryFee != null) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(color: theme.colorScheme.outlineVariant),
          const SizedBox(height: AppSpacing.sm),
          _AmountRow(
            label: 'Subtotal',
            value: _formatAmount(order.subtotal!, order.currency),
          ),
          _AmountRow(
            label: 'Envío',
            value: _formatAmount(order.deliveryFee!, order.currency),
          ),
        ],
      ],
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

class _FulfillmentSection extends StatelessWidget {
  const _FulfillmentSection({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDelivery = order.fulfillmentType.requiresAddress;
    final isService = order.isServiceOrder;
    // A service at the customer's address keeps where the professional goes.
    final showsAddress = isDelivery || order.isServiceAtCustomerAddress;
    final address = _nonEmpty(order.address);
    final notes = _nonEmpty(order.notes);
    final estimatedDeliveryAt = order.estimatedDeliveryAt;
    final estimatedMinutes = order.estimatedDeliveryMinutes;

    return Column(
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
                order.isServiceAtCustomerAddress
                    ? Icons.home_repair_service_rounded
                    : isDelivery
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
                    orderModalityLabel(
                      order.fulfillmentType,
                      isServiceOrder: isService,
                      atCustomerAddress: order.isServiceAtCustomerAddress,
                    ),
                    key: const ValueKey('order_confirmation_fulfillment_type'),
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
        if (showsAddress && address != null) ...[
          const SizedBox(height: AppSpacing.md),
          _DetailRow(
            icon: Icons.location_on_outlined,
            label: isService
                ? 'Dirección del servicio'
                : 'Dirección de entrega',
            value: address,
          ),
        ],
        // Services have no ETA: the merchant agrees the time by phone.
        if (isService) ...[
          const SizedBox(height: AppSpacing.md),
          const _DetailRow(
            icon: Icons.phone_in_talk_outlined,
            label: 'Coordinación',
            value: 'El comercio te contactará para acordar el día y la hora.',
          ),
        ] else if (estimatedDeliveryAt != null) ...[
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
        if (!isDelivery && !isService) ...[
          const SizedBox(height: AppSpacing.md),
          _DetailRow(
            icon: Icons.shopping_bag_outlined,
            label: 'Retiro',
            value: 'Retira tu pedido en ${order.merchantName}.',
          ),
        ],
        if (showsAddress && _nonEmpty(order.addressReference) != null) ...[
          const SizedBox(height: AppSpacing.md),
          _DetailRow(
            icon: Icons.signpost_outlined,
            label: 'Referencia',
            value: order.addressReference!.trim(),
          ),
        ],
        if (_nonEmpty(order.contactPhone) != null) ...[
          const SizedBox(height: AppSpacing.md),
          _DetailRow(
            icon: Icons.phone_outlined,
            label: 'Contacto',
            value: order.contactPhone!.trim(),
          ),
        ],
        if (OrderPaymentPresenter.summary(
              method: order.paymentMethod,
              cashAmount: order.cashAmount,
              changeDue: order.changeDue,
              status: order.paymentStatus,
              currency: order.currency,
            )
            case final payment?) ...[
          const SizedBox(height: AppSpacing.md),
          _DetailRow(
            icon: Icons.payments_outlined,
            label: 'Pago',
            value: payment,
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
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _StatusSection extends StatelessWidget {
  const _StatusSection({required this.order});

  final OrderConfirmationData order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presentation = OrderStatusPresenter.presentation(
      order.status,
      fulfillmentType: order.fulfillmentType,
      isService: order.isServiceOrder,
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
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

String _formatAmount(double amount, String currency) =>
    CurrencyFormatter.format(amount, currency);
