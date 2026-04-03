import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../../../orders/domain/repositories/orders_repository.dart';
import '../../../orders/presentation/pages/checkout_page.dart';
import '../../../orders/presentation/pages/order_tracking_page.dart';
import '../../../orders/presentation/viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/commerce_products_viewmodel.dart';

class CommercePage extends ConsumerStatefulWidget {
  const CommercePage({super.key, required this.commerce});

  final Commerce commerce;

  @override
  ConsumerState<CommercePage> createState() => _CommercePageState();
}

class _CommercePageState extends ConsumerState<CommercePage> {
  final Map<String, int> _selectedQuantities = <String, int>{};
  bool _isNavigatingToCheckout = false;

  int _quantityFor(Product product) => _selectedQuantities[product.id] ?? 0;

  int get _selectedUnitsCount =>
      _selectedQuantities.values.fold(0, (sum, quantity) => sum + quantity);

  double _selectedTotal(List<Product> products) {
    final priceByProduct = <String, double>{
      for (final product in products) product.id: product.price,
    };
    var total = 0.0;
    for (final entry in _selectedQuantities.entries) {
      total += (priceByProduct[entry.key] ?? 0) * entry.value;
    }
    return total;
  }

  List<CheckoutLine> _checkoutLines(List<Product> products) {
    final productById = <String, Product>{
      for (final product in products) product.id: product,
    };
    final lines = <CheckoutLine>[];
    for (final entry in _selectedQuantities.entries) {
      final product = productById[entry.key];
      if (product == null || entry.value <= 0) continue;
      lines.add(CheckoutLine(product: product, quantity: entry.value));
    }
    return lines;
  }

  void _addProduct(Product product) {
    setState(() {
      final currentQuantity = _selectedQuantities[product.id] ?? 0;
      _selectedQuantities[product.id] = currentQuantity + 1;
    });
  }

  void _removeProduct(Product product) {
    setState(() {
      final currentQuantity = _selectedQuantities[product.id] ?? 0;
      if (currentQuantity <= 1) {
        _selectedQuantities.remove(product.id);
        return;
      }
      _selectedQuantities[product.id] = currentQuantity - 1;
    });
  }

  Future<void> _openCheckout(List<Product> products) async {
    if (_isNavigatingToCheckout) return;
    final lines = _checkoutLines(products);
    if (lines.isEmpty) return;

    setState(() {
      _isNavigatingToCheckout = true;
    });

    try {
      final result = await Navigator.of(context).push<OrderCreationResult>(
        MaterialPageRoute<OrderCreationResult>(
          builder: (_) => CheckoutPage(commerce: widget.commerce, lines: lines),
        ),
      );
      if (!mounted || result == null) return;

      setState(() {
        _selectedQuantities.clear();
      });

      ref.invalidate(ordersHistoryViewModelProvider);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pedido confirmado.')));

      final orderId = result.orderId?.trim();
      if (orderId == null || orderId.isEmpty) return;

      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => OrderTrackingPage(orderId: orderId),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isNavigatingToCheckout = false;
        });
      }
    }
  }

  String _selectedProductsLabel(int count) {
    final productWord = count == 1 ? 'producto' : 'productos';
    final selectedWord = count == 1 ? 'seleccionado' : 'seleccionados';
    return '$count $productWord $selectedWord';
  }

  String _resolveCatalogErrorMessage(Object error, String fallbackMessage) {
    if (error is CatalogException) {
      final message = error.message.trim();
      if (message.isNotEmpty) return message;
    }
    return fallbackMessage;
  }

  @override
  Widget build(BuildContext context) {
    final productsState = ref.watch(
      commerceProductsViewModelProvider(widget.commerce.id),
    );

    return _buildMaterial(
      context,
      ref,
      productsState,
      commerce: widget.commerce,
    );
  }

  Widget _buildMaterial(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Product>> productsState, {
    required Commerce commerce,
  }) {
    final products = productsState.valueOrNull;
    final selectedUnits = _selectedUnitsCount;
    final selectedTotal = products == null ? 0.0 : _selectedTotal(products);

    return Scaffold(
      appBar: AppBar(title: Text(commerce.name)),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[Color(0xFFFAFBFF), Color(0xFFF3F5FB)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref
                .read(commerceProductsViewModelProvider(commerce.id).notifier)
                .refresh(),
            child: _buildMaterialBody(
              context,
              productsState,
              commerce: commerce,
            ),
          ),
        ),
      ),
      bottomNavigationBar: products == null || selectedUnits == 0
          ? null
          : SafeArea(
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
                              _selectedProductsLabel(selectedUnits),
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(color: Colors.white),
                            ),
                            Text(
                              'Total: ${CurrencyFormatter.formatGuarani(selectedTotal)}',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: const Color(0xFFE4E8F2)),
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        key: const ValueKey('place_order_button'),
                        onPressed: _isNavigatingToCheckout
                            ? null
                            : () => _openCheckout(products),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFF3B30),
                          foregroundColor: Colors.white,
                        ),
                        child: _isNavigatingToCheckout
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Text('Ir al checkout'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildMaterialBody(
    BuildContext context,
    AsyncValue<List<Product>> productsState, {
    required Commerce commerce,
  }) {
    return productsState.when(
      loading: () => _buildLoadingList(),
      error: (error, _) => _buildMessageList(
        context,
        _resolveCatalogErrorMessage(
          error,
          'Ocurrió un error al cargar productos.',
        ),
      ),
      data: (products) =>
          _buildProductList(context, commerce: commerce, products: products),
    );
  }

  Widget _buildLoadingList() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 120),
        Center(child: CircularProgressIndicator()),
      ],
    );
  }

  Widget _buildMessageList(BuildContext context, String message) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }

  Widget _buildProductList(
    BuildContext context, {
    required Commerce commerce,
    required List<Product> products,
  }) {
    final theme = Theme.of(context);
    return ListView.separated(
      key: const ValueKey('commerce_product_list'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: products.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(commerce.name, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(commerce.category, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _StatPill(
                        icon: Icons.schedule_rounded,
                        label: '~${commerce.deliveryMinutes} min',
                      ),
                      const SizedBox(width: 8),
                      _StatPill(
                        icon: Icons.star_rounded,
                        label: commerce.rating.toStringAsFixed(1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        final product = products[index - 1];
        final quantity = _quantityFor(product);
        return Card(
          color: quantity > 0 ? const Color(0xFFFFF1EF) : Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F4FA),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        CurrencyFormatter.formatGuarani(product.price),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: const Color(0xFF10131A),
                        ),
                      ),
                    ),
                  ],
                ),
                if (product.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(product.description, style: theme.textTheme.bodyMedium),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Spacer(),
                    if (quantity == 0)
                      FilledButton.tonal(
                        key: ValueKey('add_product_${product.id}'),
                        onPressed: () => _addProduct(product),
                        child: const Text('Agregar'),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF3B30),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: ValueKey('decrease_product_${product.id}'),
                              tooltip: 'Quitar ${product.name}',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              onPressed: () => _removeProduct(product),
                              color: Colors.white,
                              icon: const Icon(Icons.remove_rounded, size: 18),
                            ),
                            SizedBox(
                              width: 24,
                              child: Text(
                                '$quantity',
                                key: ValueKey('quantity_product_${product.id}'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            IconButton(
                              key: ValueKey('increase_product_${product.id}'),
                              tooltip: 'Agregar ${product.name}',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              onPressed: () => _addProduct(product),
                              color: Colors.white,
                              icon: const Icon(Icons.add_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4FA),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: const Color(0xFF5B6B84)),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF5B6B84),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
