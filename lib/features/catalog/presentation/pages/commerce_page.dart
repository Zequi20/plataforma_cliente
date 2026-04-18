import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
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
  const CommercePage({
    super.key,
    required this.commerce,
    this.orderIdToUpdate,
    this.orderVersionToUpdate,
  });

  final Commerce commerce;
  final String? orderIdToUpdate;
  final int? orderVersionToUpdate;

  @override
  ConsumerState<CommercePage> createState() => _CommercePageState();
}

enum _CatalogTypeFilter {
  all('Todos'),
  products('Productos'),
  services('Servicios');

  const _CatalogTypeFilter(this.label);

  final String label;

  bool matches(Product item) {
    return switch (this) {
      _CatalogTypeFilter.all => true,
      _CatalogTypeFilter.products => item.type.isProduct,
      _CatalogTypeFilter.services => item.type.isService,
    };
  }

  String singularLabel() {
    return switch (this) {
      _CatalogTypeFilter.all => 'ítems',
      _CatalogTypeFilter.products => 'productos',
      _CatalogTypeFilter.services => 'servicios',
    };
  }
}

class _CommercePageState extends ConsumerState<CommercePage> {
  final Map<String, int> _selectedQuantities = <String, int>{};
  late final TextEditingController _searchController;
  String _searchQuery = '';
  _CatalogTypeFilter _selectedTypeFilter = _CatalogTypeFilter.all;
  bool _isNavigatingToCheckout = false;
  bool get _isUpdatingOrder =>
      (widget.orderIdToUpdate?.trim().isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController()..addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final nextQuery = _searchController.text;
    if (nextQuery == _searchQuery) return;
    setState(() {
      _searchQuery = nextQuery;
    });
  }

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
          builder: (_) => CheckoutPage(
            commerce: widget.commerce,
            lines: lines,
            orderIdToUpdate: widget.orderIdToUpdate,
            orderVersionToUpdate: widget.orderVersionToUpdate,
          ),
        ),
      );
      if (!mounted || result == null) return;

      setState(() {
        _selectedQuantities.clear();
      });

      ref.invalidate(ordersHistoryViewModelProvider);
      if (_isUpdatingOrder) {
        ref.invalidate(orderDetailProvider(widget.orderIdToUpdate!.trim()));
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isUpdatingOrder
                ? 'Ítems agregados al pedido.'
                : 'Pedido confirmado.',
          ),
        ),
      );

      if (_isUpdatingOrder) {
        Navigator.of(context).pop();
        return;
      }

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

  String _selectedItemsLabel(int count) {
    final itemWord = count == 1 ? 'ítem' : 'ítems';
    final selectedWord = count == 1 ? 'seleccionado' : 'seleccionados';
    return '$count $itemWord $selectedWord';
  }

  String _emptyStateMessage({required String query}) {
    final itemLabel = _selectedTypeFilter.singularLabel();
    if (query.isNotEmpty) {
      return 'No encontramos $itemLabel para "$query".';
    }

    if (_selectedTypeFilter == _CatalogTypeFilter.all) {
      return 'No hay ítems disponibles en este comercio.';
    }

    return 'No hay $itemLabel disponibles en este comercio.';
  }

  String _resolveCatalogErrorMessage(Object error, String fallbackMessage) {
    if (error is CatalogException) {
      final message = error.message.trim();
      if (message.isNotEmpty) return message;
    }
    return fallbackMessage;
  }

  List<Product> _filteredProducts(List<Product> products) {
    final productsByType = <Product>[
      for (final product in products)
        if (_selectedTypeFilter.matches(product)) product,
    ];

    final query = _normalizeSearchText(_searchQuery);
    if (query.isEmpty) return productsByType;

    final tokens = query
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);

    return <Product>[
      for (final product in productsByType)
        if (_matchesProductQuery(product, query: query, tokens: tokens))
          product,
    ];
  }

  void _selectTypeFilter(_CatalogTypeFilter nextFilter) {
    if (_selectedTypeFilter == nextFilter) return;
    setState(() {
      _selectedTypeFilter = nextFilter;
    });
  }

  bool _matchesProductQuery(
    Product product, {
    required String query,
    required List<String> tokens,
  }) {
    final haystack = _normalizeSearchText(
      '${product.name} ${product.description}',
    );
    if (haystack.contains(query)) return true;
    if (tokens.isEmpty) return false;
    for (final token in tokens) {
      if (!haystack.contains(token)) return false;
    }
    return true;
  }

  String _normalizeSearchText(String value) {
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
      body: AppGradientSurface(
        child: RefreshIndicator(
          onRefresh: () => ref
              .read(commerceProductsViewModelProvider(commerce.id).notifier)
              .refresh(),
          child: _buildMaterialBody(context, productsState, commerce: commerce),
        ),
      ),
      bottomNavigationBar: products == null || selectedUnits == 0
          ? null
          : AppBottomActionBar(
              leading: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedItemsLabel(selectedUnits),
                    style: Theme.of(
                      context,
                    ).textTheme.titleSmall?.copyWith(color: Colors.white),
                  ),
                  Text(
                    'Total: ${CurrencyFormatter.formatGuarani(selectedTotal)}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.bottomBarSecondaryText,
                    ),
                  ),
                ],
              ),
              trailing: FilledButton(
                key: const ValueKey('place_order_button'),
                onPressed: _isNavigatingToCheckout
                    ? null
                    : () => _openCheckout(products),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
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
                    : Text(
                        _isUpdatingOrder
                            ? 'Agregar al pedido'
                            : 'Ir al checkout',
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
          'Ocurrió un error al cargar el catálogo.',
        ),
      ),
      data: (products) => _buildProductList(
        context,
        commerce: commerce,
        visibleProducts: _filteredProducts(products),
      ),
    );
  }

  Widget _buildLoadingList() {
    return const AppScrollableState(child: CircularProgressIndicator());
  }

  Widget _buildMessageList(BuildContext context, String message) {
    return AppScrollableState(
      horizontalPadding: AppInsets.messageHorizontal,
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    );
  }

  Widget _buildProductList(
    BuildContext context, {
    required Commerce commerce,
    required List<Product> visibleProducts,
  }) {
    final theme = Theme.of(context);
    final trimmedQuery = _searchQuery.trim();
    final hasQuery = trimmedQuery.isNotEmpty;
    final showNoResults = visibleProducts.isEmpty;
    final itemCount = showNoResults ? 3 : visibleProducts.length + 2;

    return ListView.separated(
      key: const ValueKey('commerce_product_list'),
      padding: AppInsets.listPage,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Card(
            child: Padding(
              padding: AppInsets.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CommerceSummaryLogo(imageUrl: commerce.imageUrl),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(commerce.name, style: theme.textTheme.titleLarge),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          commerce.category,
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Row(
                          children: [
                            AppIconLabelPill(
                              icon: Icons.schedule_rounded,
                              label: '~${commerce.deliveryMinutes} min',
                            ),
                            const SizedBox(width: AppSpacing.md),
                            AppIconLabelPill(
                              icon: Icons.star_rounded,
                              label: commerce.rating.toStringAsFixed(1),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (index == 1) {
          return Card(
            child: Padding(
              padding: AppInsets.cardCompact,
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: Theme.of(context).colorScheme.secondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('commerce_products_search_input'),
                          controller: _searchController,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Buscar productos o servicios',
                            hintStyle: theme.textTheme.bodyMedium,
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF212834),
                          ),
                        ),
                      ),
                      if (hasQuery)
                        IconButton(
                          tooltip: 'Limpiar búsqueda',
                          visualDensity: VisualDensity.compact,
                          onPressed: _searchController.clear,
                          icon: const Icon(Icons.close_rounded),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final filter in _CatalogTypeFilter.values)
                        ChoiceChip(
                          key: ValueKey('commerce_filter_${filter.name}'),
                          label: Text(filter.label),
                          selected: _selectedTypeFilter == filter,
                          onSelected: (selected) {
                            if (!selected) return;
                            _selectTypeFilter(filter);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        if (showNoResults) {
          return Card(
            child: Padding(
              padding: AppInsets.cardCompact,
              child: Text(
                _emptyStateMessage(query: trimmedQuery),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          );
        }

        final product = visibleProducts[index - 2];
        final quantity = _quantityFor(product);
        return Card(
          color: quantity > 0 ? const Color(0xFFFFF1EF) : Colors.white,
          child: Padding(
            padding: AppInsets.cardCompact,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProductImageThumbnail(
                  imageUrl: product.imageUrl,
                  type: product.type,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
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
                          const SizedBox(width: AppSpacing.sm),
                          AppPill(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            child: Text(
                              product.type.label,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          AppPill(
                            child: Text(
                              CurrencyFormatter.formatGuarani(product.price),
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (product.description.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          product.description,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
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
                            AppPill(
                              color: Theme.of(context).colorScheme.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    key: ValueKey(
                                      'decrease_product_${product.id}',
                                    ),
                                    tooltip: 'Quitar ${product.name}',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 30,
                                      minHeight: 30,
                                    ),
                                    onPressed: () => _removeProduct(product),
                                    color: Colors.white,
                                    icon: const Icon(
                                      Icons.remove_rounded,
                                      size: 18,
                                    ),
                                  ),
                                  SizedBox(
                                    width: 24,
                                    child: Text(
                                      '$quantity',
                                      key: ValueKey(
                                        'quantity_product_${product.id}',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(color: Colors.white),
                                    ),
                                  ),
                                  IconButton(
                                    key: ValueKey(
                                      'increase_product_${product.id}',
                                    ),
                                    tooltip: 'Agregar ${product.name}',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 30,
                                      minHeight: 30,
                                    ),
                                    onPressed: () => _addProduct(product),
                                    color: Colors.white,
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProductImageThumbnail extends StatelessWidget {
  const _ProductImageThumbnail({this.imageUrl, required this.type});

  final String? imageUrl;
  final CatalogItemType type;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return _ProductImageThumbnailFallback(type: type);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        trimmedImageUrl,
        width: 72,
        height: 72,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const AppShimmerPlaceholder(
            width: 72,
            height: 72,
            borderRadius: BorderRadius.all(Radius.circular(14)),
          );
        },
        errorBuilder: (_, _, _) => _ProductImageThumbnailFallback(type: type),
      ),
    );
  }
}

class _ProductImageThumbnailFallback extends StatelessWidget {
  const _ProductImageThumbnailFallback({required this.type});

  final CatalogItemType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFFFFF0EE), Color(0xFFFFDCD8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(
        type.isService ? Icons.handyman_rounded : Icons.fastfood_rounded,
        color: const Color(0xFFFF3B30),
        size: 30,
      ),
    );
  }
}

class _CommerceSummaryLogo extends StatelessWidget {
  const _CommerceSummaryLogo({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return const _CommerceSummaryLogoFallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.network(
        trimmedImageUrl,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const AppShimmerPlaceholder(
            width: 56,
            height: 56,
            borderRadius: BorderRadius.all(Radius.circular(16)),
          );
        },
        errorBuilder: (_, _, _) => const _CommerceSummaryLogoFallback(),
      ),
    );
  }
}

class _CommerceSummaryLogoFallback extends StatelessWidget {
  const _CommerceSummaryLogoFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFFFFF0EE), Color(0xFFFFDCD8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Icon(
        Icons.storefront_rounded,
        color: Color(0xFFFF3B30),
        size: 26,
      ),
    );
  }
}
