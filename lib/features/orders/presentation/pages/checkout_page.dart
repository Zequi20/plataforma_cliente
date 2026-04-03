import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../../catalog/domain/entities/commerce.dart';
import '../../../catalog/domain/entities/product.dart';
import '../../domain/entities/order_item_input.dart';
import '../../domain/repositories/orders_repository.dart';
import '../viewmodels/orders_viewmodel.dart';

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({super.key, required this.commerce, required this.lines});

  final Commerce commerce;
  final List<CheckoutLine> lines;

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  static const double _deliveryFee = 7000;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  bool _isSubmitting = false;

  double get _subtotal {
    return widget.lines.fold<double>(
      0,
      (sum, line) => sum + (line.product.price * line.quantity),
    );
  }

  double get _total => _subtotal + _deliveryFee;

  @override
  void dispose() {
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _validateAddress(String? value) {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) {
      return 'Ingresa la dirección de entrega.';
    }
    if (normalized.length < 6) {
      return 'La dirección es demasiado corta.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final result = await ref
          .read(ordersRepositoryProvider)
          .createOrder(
            merchantId: widget.commerce.id,
            address: _addressController.text,
            notes: _notesController.text,
            items: <OrderItemInput>[
              for (final line in widget.lines)
                OrderItemInput(
                  productId: line.product.id,
                  quantity: line.quantity,
                ),
            ],
          );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;

      final errorMessage = error is OrderCreationException
          ? error.message
          : 'No se pudo enviar el pedido. Intenta nuevamente.';
      await showGenericErrorDialog(
        context,
        title: 'Error en checkout',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[Color(0xFFFAFBFF), Color(0xFFF3F5FB)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _CommerceCard(commerce: widget.commerce),
                const SizedBox(height: 12),
                _CheckoutItemsCard(lines: widget.lines),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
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
                              'Entrega',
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
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const ValueKey('checkout_notes'),
                          controller: _notesController,
                          minLines: 2,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Notas (opcional)',
                            hintText: 'Ej: tocar timbre, dejar en portería',
                          ),
                          enabled: !_isSubmitting,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF10131A),
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2910131A),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total',
                        style: Theme.of(
                          context,
                        ).textTheme.titleSmall?.copyWith(color: Colors.white),
                      ),
                      Text(
                        CurrencyFormatter.formatGuarani(_total),
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  key: const ValueKey('checkout_confirm_button'),
                  onPressed: _isSubmitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF3B30),
                    foregroundColor: Colors.white,
                  ),
                  child: _isSubmitting
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                      : const Text('Confirmar pedido'),
                ),
              ],
            ),
          ),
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
        padding: const EdgeInsets.all(16),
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
  const _CheckoutItemsCard({required this.lines});

  static const double _deliveryFee = 7000;

  final List<CheckoutLine> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = lines.fold<double>(
      0,
      (sum, line) => sum + (line.product.price * line.quantity),
    );
    final total = subtotal + _deliveryFee;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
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
            const SizedBox(height: 4),
            _SummaryRow(
              label: 'Envío',
              value: CurrencyFormatter.formatGuarani(_deliveryFee),
            ),
            const SizedBox(height: 4),
            _SummaryRow(
              label: 'Total',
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
