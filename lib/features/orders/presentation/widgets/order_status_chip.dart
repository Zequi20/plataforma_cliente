import 'package:flutter/material.dart';

import '../../domain/entities/order_fulfillment_type.dart';
import '../utils/order_status_presenter.dart';

class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip({
    super.key,
    required this.status,
    this.fulfillmentType = OrderFulfillmentType.delivery,
    this.isService = false,
  });

  final String status;
  final OrderFulfillmentType fulfillmentType;
  final bool isService;

  @override
  Widget build(BuildContext context) {
    final normalizedStatus = OrderStatusPresenter.normalize(status);
    final colorScheme = Theme.of(context).colorScheme;
    final backgroundColor = _backgroundColor(colorScheme, normalizedStatus);
    final foregroundColor = _foregroundColor(colorScheme, normalizedStatus);

    return Chip(
      backgroundColor: backgroundColor,
      side: BorderSide(color: colorScheme.outlineVariant),
      labelStyle: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(color: foregroundColor),
      label: Text(
        OrderStatusPresenter.label(
          status,
          fulfillmentType: fulfillmentType,
          isService: isService,
        ),
      ),
    );
  }

  Color _backgroundColor(ColorScheme colorScheme, String status) {
    switch (status) {
      case 'DELIVERED':
        return colorScheme.tertiaryContainer;
      case 'CANCELLED':
        return colorScheme.errorContainer;
      case 'IN_TRANSIT':
      case 'ASSIGNED':
        return colorScheme.primaryContainer;
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Color _foregroundColor(ColorScheme colorScheme, String status) {
    switch (status) {
      case 'DELIVERED':
        return colorScheme.onTertiaryContainer;
      case 'CANCELLED':
        return colorScheme.onErrorContainer;
      case 'IN_TRANSIT':
      case 'ASSIGNED':
        return colorScheme.onPrimaryContainer;
      default:
        return colorScheme.onSurfaceVariant;
    }
  }
}
