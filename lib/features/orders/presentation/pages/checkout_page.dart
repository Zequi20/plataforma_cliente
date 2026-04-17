import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/entities/product.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';
import '../viewmodels/orders_viewmodel.dart';

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({
    super.key,
    required this.commerce,
    required this.lines,
    this.orderIdToUpdate,
    this.orderVersionToUpdate,
  });

  final Commerce commerce;
  final List<CheckoutLine> lines;
  final String? orderIdToUpdate;
  final int? orderVersionToUpdate;

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  static const double _deliveryFee = 7000;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  bool _isSubmitting = false;
  OrderFulfillmentType _fulfillmentType = OrderFulfillmentType.delivery;
  bool get _isUpdatingOrder =>
      (widget.orderIdToUpdate?.trim().isNotEmpty ?? false);

  double get _subtotal {
    return widget.lines.fold<double>(
      0,
      (sum, line) => sum + (line.product.price * line.quantity),
    );
  }

  bool get _shouldChargeDeliveryFee =>
      !_isUpdatingOrder && _fulfillmentType == OrderFulfillmentType.delivery;

  double get _total =>
      _subtotal + (_shouldChargeDeliveryFee ? _deliveryFee : 0);

  String get _orderCurrency {
    if (widget.lines.isEmpty) return 'PYG';
    final normalizedCurrency = widget.lines.first.product.currency
        .trim()
        .toUpperCase();
    if (normalizedCurrency.isNotEmpty) return normalizedCurrency;
    return 'PYG';
  }

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _validateAddress(String? value) {
    if (!_fulfillmentType.requiresAddress) {
      return null;
    }
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) {
      return 'Ingresa la dirección de entrega.';
    }
    if (normalized.length < 6) {
      return 'La dirección es demasiado corta.';
    }
    return null;
  }

  void _selectFulfillmentType(OrderFulfillmentType nextType) {
    if (_isUpdatingOrder) return;
    if (_fulfillmentType == nextType) return;
    if (_isSubmitting) return;

    setState(() {
      _fulfillmentType = nextType;
      if (!nextType.requiresAddress) {
        _addressController.clear();
      }
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    if (_isUpdatingOrder && !_canUpdateOrderVersion()) {
      await showGenericErrorDialog(
        context,
        title: 'Error al actualizar pedido',
        details: 'No se pudo obtener la versión actual del pedido.',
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
      final items = <OrderItemInput>[
        for (final line in widget.lines)
          OrderItemInput(productId: line.product.id, quantity: line.quantity),
      ];
      final repository = ref.read(ordersRepositoryProvider);
      final orderIdToUpdate = widget.orderIdToUpdate?.trim();
      final orderVersionToUpdate = widget.orderVersionToUpdate;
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
              address: _fulfillmentType.requiresAddress
                  ? _addressController.text
                  : null,
              notes: _notesController.text,
              items: items,
            );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;

      final errorMessage = error is OrderCreationException
          ? error.message
          : _isUpdatingOrder
          ? 'No se pudo actualizar el pedido. Intenta nuevamente.'
          : 'No se pudo enviar el pedido. Intenta nuevamente.';
      await showGenericErrorDialog(
        context,
        title: _isUpdatingOrder
            ? 'Error al actualizar pedido'
            : 'Error en checkout',
        details: errorMessage,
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

  @override
  Widget build(BuildContext context) {
    final totalLabel = _isUpdatingOrder ? 'Productos' : 'Total';
    final totalAmount = _isUpdatingOrder ? _subtotal : _total;
    final confirmLabel = _isUpdatingOrder
        ? 'Agregar al pedido'
        : 'Confirmar pedido';

    return Scaffold(
      appBar: AppBar(
        title: Text(_isUpdatingOrder ? 'Agregar productos' : 'Checkout'),
      ),
      body: AppGradientSurface(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppInsets.listPage,
            children: [
              _CommerceCard(commerce: widget.commerce),
              const SizedBox(height: 12),
              _CheckoutItemsCard(
                lines: widget.lines,
                showDeliveryFee: _shouldChargeDeliveryFee,
              ),
              if (!_isUpdatingOrder) ...[
                const SizedBox(height: 12),
                _FulfillmentTypeCard(
                  selectedType: _fulfillmentType,
                  enabled: !_isSubmitting,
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
                                  color: const Color(0xFFFFEAE8),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.location_on_outlined,
                                  color: Color(0xFFFF3B30),
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Dirección de entrega',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('checkout_address'),
                            controller: _addressController,
                            decoration: const InputDecoration(
                              labelText: 'Dirección',
                              hintText: 'Ej: Av. Santa Teresa 2450',
                            ),
                            validator: _validateAddress,
                            enabled: !_isSubmitting,
                          ),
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
            Text(
              totalLabel,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: Colors.white),
            ),
            Text(
              CurrencyFormatter.formatGuarani(totalAmount),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: Colors.white),
            ),
          ],
        ),
        trailing: FilledButton(
          key: const ValueKey('checkout_confirm_button'),
          onPressed:
              _isSubmitting || (_isUpdatingOrder && !_canUpdateOrderVersion())
              ? null
              : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Colors.white,
          ),
          child: _isSubmitting
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Text(confirmLabel),
        ),
      ),
    );
  }
}

class _FulfillmentTypeCard extends StatelessWidget {
  const _FulfillmentTypeCard({
    required this.selectedType,
    required this.enabled,
    required this.onChanged,
  });

  final OrderFulfillmentType selectedType;
  final bool enabled;
  final ValueChanged<OrderFulfillmentType> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDelivery = selectedType == OrderFulfillmentType.delivery;
    final description = isDelivery
        ? 'Te llevamos el pedido a la dirección que indiques.'
        : 'Retiras tu pedido directamente en el local.';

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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('checkout_fulfillment_delivery'),
                  label: const Text('Delivery'),
                  selected: isDelivery,
                  onSelected: enabled
                      ? (isSelected) {
                          if (!isSelected) return;
                          onChanged(OrderFulfillmentType.delivery);
                        }
                      : null,
                ),
                ChoiceChip(
                  key: const ValueKey('checkout_fulfillment_pickup'),
                  label: const Text('Pickup'),
                  selected: !isDelivery,
                  onSelected: enabled
                      ? (isSelected) {
                          if (!isSelected) return;
                          onChanged(OrderFulfillmentType.pickup);
                        }
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(description, style: Theme.of(context).textTheme.bodySmall),
          ],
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
  });

  final TextEditingController controller;
  final bool enabled;
  final OrderFulfillmentType fulfillmentType;

  @override
  Widget build(BuildContext context) {
    final hintText = fulfillmentType == OrderFulfillmentType.delivery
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
                    color: const Color(0xFFEFF3FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.notes_rounded,
                    color: Color(0xFF3C5DD8),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text('Notas', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('checkout_notes'),
              controller: controller,
              minLines: 2,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Notas (opcional)',
                hintText: hintText,
              ),
              enabled: enabled,
            ),
          ],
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
                    color: const Color(0xFFFFEAE8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    size: 20,
                    color: Color(0xFFFF3B30),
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
              '${commerce.category} • ~${commerce.deliveryMinutes} min',
              style: Theme.of(context).textTheme.bodyMedium,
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
  });

  static const double _deliveryFee = 7000;

  final List<CheckoutLine> lines;
  final bool showDeliveryFee;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = lines.fold<double>(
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
                    color: const Color(0xFFEFF3FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.receipt_long_outlined,
                    color: Color(0xFF3C5DD8),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text('Tu pedido', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${line.quantity} x ${line.product.name}'),
                    ),
                    Text(
                      CurrencyFormatter.formatGuarani(line.lineTotal),
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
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
              label: showDeliveryFee ? 'Total' : 'Productos',
              value: CurrencyFormatter.formatGuarani(total),
              isEmphasized: true,
            ),
          ],
        ),
      ),
    );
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
