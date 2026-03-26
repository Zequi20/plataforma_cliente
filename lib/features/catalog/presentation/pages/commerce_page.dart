import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../../orders/domain/entities/order_item_input.dart';
import '../../../orders/domain/repositories/orders_repository.dart';
import '../../../orders/presentation/viewmodels/orders_viewmodel.dart';
import '../viewmodels/commerce_products_viewmodel.dart';

class CommercePage extends ConsumerStatefulWidget {
  const CommercePage({super.key, required this.commerce});

  final Commerce commerce;

  @override
  ConsumerState<CommercePage> createState() => _CommercePageState();
}

class _CommercePageState extends ConsumerState<CommercePage> {
  final Map<String, int> _selectedQuantities = <String, int>{};
  bool _isSubmittingOrder = false;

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

  List<_OrderLine> _orderLines(List<Product> products) {
    final productById = <String, Product>{
      for (final product in products) product.id: product,
    };
    final lines = <_OrderLine>[];
    for (final entry in _selectedQuantities.entries) {
      final product = productById[entry.key];
      if (product == null || entry.value <= 0) continue;
      lines.add(_OrderLine(product: product, quantity: entry.value));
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

  Future<void> _confirmOrder(
    BuildContext context,
    List<Product> products,
  ) async {
    if (_isSubmittingOrder) return;

    final lines = _orderLines(products);
    if (lines.isEmpty) return;

    final total = lines.fold<double>(
      0,
      (sum, line) => sum + line.product.price * line.quantity,
    );

    final isConfirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirmar pedido'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${line.quantity} x ${line.product.name}',
                            ),
                          ),
                          Text(
                            CurrencyFormatter.formatGuarani(
                              line.product.price * line.quantity,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Divider(),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Total: ${CurrencyFormatter.formatGuarani(total)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('confirm_order_button'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    );

    if (!mounted || isConfirmed != true) return;

    await _createOrder(lines);
  }

  Future<void> _createOrder(List<_OrderLine> lines) async {
    setState(() {
      _isSubmittingOrder = true;
    });

    try {
      await ref
          .read(ordersRepositoryProvider)
          .createOrder(
            merchantId: widget.commerce.id,
            items: <OrderItemInput>[
              for (final line in lines)
                OrderItemInput(
                  productId: line.product.id,
                  quantity: line.quantity,
                ),
            ],
          );
      if (!mounted) return;

      setState(() {
        _selectedQuantities.clear();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pedido enviado.')));
    } catch (error) {
      if (!mounted) return;

      final errorMessage = error is OrderCreationException
          ? error.message
          : 'No se pudo enviar el pedido. Intenta nuevamente.';
      await showGenericErrorDialog(
        context,
        title: 'Error',
        details: errorMessage,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmittingOrder = false;
        });
      }
    }
  }

  String _selectedProductsLabel(int count) {
    final productWord = count == 1 ? 'producto' : 'productos';
    final selectedWord = count == 1 ? 'seleccionado' : 'seleccionados';
    return '$count $productWord $selectedWord';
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
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref
              .read(commerceProductsViewModelProvider(commerce.id).notifier)
              .refresh(),
          child: _buildMaterialBody(context, productsState, commerce: commerce),
        ),
      ),
      bottomNavigationBar: products == null || selectedUnits == 0
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedProductsLabel(selectedUnits),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              'Total: ${CurrencyFormatter.formatGuarani(selectedTotal)}',
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        key: const ValueKey('place_order_button'),
                        onPressed: _isSubmittingOrder
                            ? null
                            : () => _confirmOrder(context, products),
                        child: _isSubmittingOrder
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Hacer pedido'),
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
      error: (_, _) =>
          _buildMessageList(context, 'Ocurrió un error al cargar productos.'),
      data: (products) =>
          _buildProductList(context, commerce: commerce, products: products),
    );
  }

  Widget _buildLoadingList() {
    return ListView(
      physics: AlwaysScrollableScrollPhysics(),
      children: [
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

  Widget _buildProductList(
    BuildContext context, {
    required Commerce commerce,
    required List<Product> products,
  }) {
    return ListView.separated(
      key: const ValueKey('commerce_product_list'),
      padding: const EdgeInsets.all(16),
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
                  Text(
                    commerce.category,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Entrega: ~${commerce.deliveryMinutes} min • Rating: ${commerce.rating.toStringAsFixed(1)}',
                  ),
                ],
              ),
            ),
          );
        }

        final product = products[index - 1];
        final quantity = _quantityFor(product);
        return Card(
          color: quantity > 0
              ? Theme.of(context).colorScheme.secondaryContainer
              : null,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (product.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(product.description),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      CurrencyFormatter.formatGuarani(product.price),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    if (quantity == 0)
                      FilledButton.tonal(
                        key: ValueKey('add_product_${product.id}'),
                        onPressed: () => _addProduct(product),
                        child: const Text('Agregar'),
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: ValueKey('decrease_product_${product.id}'),
                            tooltip: 'Quitar ${product.name}',
                            onPressed: () => _removeProduct(product),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '$quantity',
                            key: ValueKey('quantity_product_${product.id}'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          IconButton(
                            key: ValueKey('increase_product_${product.id}'),
                            tooltip: 'Agregar ${product.name}',
                            onPressed: () => _addProduct(product),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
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

class _OrderLine {
  const _OrderLine({required this.product, required this.quantity});

  final Product product;
  final int quantity;
}
