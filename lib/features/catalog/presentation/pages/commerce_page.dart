import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_bottom_action_bar.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../config/category_presentation_config.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../../../orders/presentation/models/order_checkout_result.dart';
import '../../../orders/presentation/pages/checkout_page.dart';
import '../../../orders/presentation/pages/order_confirmation_page.dart';
import '../../../orders/presentation/viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/commerce_products_viewmodel.dart';

class CommercePage extends ConsumerStatefulWidget {
  const CommercePage({
    super.key,
    required this.commerce,
    this.orderIdToUpdate,
    this.orderVersionToUpdate,
    this.openServicesOnly = false,
    this.initialQuantities = const <String, int>{},
  });

  final Commerce commerce;
  final String? orderIdToUpdate;
  final int? orderVersionToUpdate;
  final bool openServicesOnly;
  final Map<String, int> initialQuantities;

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
  final Map<String, Product> _selectedProductSnapshots = <String, Product>{};
  late final TextEditingController _searchController;
  String _searchQuery = '';
  _CatalogTypeFilter _selectedTypeFilter = _CatalogTypeFilter.all;
  bool _isNavigatingToCheckout = false;
  bool get _isUpdatingOrder =>
      (widget.orderIdToUpdate?.trim().isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    if (widget.openServicesOnly) {
      _selectedTypeFilter = _CatalogTypeFilter.services;
    }
    for (final entry in widget.initialQuantities.entries) {
      if (entry.value > 0) {
        _selectedQuantities[entry.key] = entry.value;
      }
    }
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

  int get _selectedUnitsCount {
    return _selectedQuantities.entries
        .where((entry) => entry.value > 0)
        .fold(0, (sum, entry) => sum + entry.value);
  }

  double _selectedTotal(List<Product> products) {
    final productById = <String, Product>{
      for (final product in products) product.id: product,
    };
    var total = 0.0;
    for (final entry in _selectedQuantities.entries) {
      final product = productById[entry.key];
      if (product == null || !product.isPurchasable) continue;
      total += product.price * entry.value;
    }
    return total;
  }

  int _unavailableSelectionCount(List<Product> products) {
    final productById = <String, Product>{
      for (final product in products) product.id: product,
    };
    return _selectedQuantities.entries.where((entry) {
      if (entry.value <= 0) return false;
      final currentProduct = productById[entry.key];
      return currentProduct == null || !currentProduct.isPurchasable;
    }).length;
  }

  List<CheckoutLine> _checkoutLines(List<Product> products) {
    final productById = <String, Product>{
      for (final product in products) product.id: product,
    };
    final lines = <CheckoutLine>[];
    for (final entry in _selectedQuantities.entries) {
      final product =
          productById[entry.key] ?? _selectedProductSnapshots[entry.key];
      if (product == null || entry.value <= 0) continue;
      lines.add(CheckoutLine(product: product, quantity: entry.value));
    }
    return lines;
  }

  void _syncCartFromCheckout(List<CheckoutLine> lines) {
    if (!mounted) return;
    setState(() {
      _selectedQuantities
        ..clear()
        ..addEntries(
          lines
              .where((line) => line.quantity > 0)
              .map(
                (line) => MapEntry<String, int>(line.product.id, line.quantity),
              ),
        );
      _selectedProductSnapshots
        ..clear()
        ..addEntries(
          lines.map(
            (line) => MapEntry<String, Product>(line.product.id, line.product),
          ),
        );
    });
  }

  /// Services are ordered on their own: the professional arranges the visit
  /// and cannot be counted on to carry products.
  bool _cartMixesWith(Product product) {
    return _selectedQuantities.entries.any((entry) {
      if (entry.value <= 0) return false;
      final selected = _selectedProductSnapshots[entry.key];
      return selected != null && selected.type != product.type;
    });
  }

  Future<bool> _confirmStartSeparateOrder(Product product) async {
    final adding = product.type.isService ? 'este servicio' : 'este producto';
    final inCart = product.type.isService ? 'productos' : 'servicios';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Los servicios se piden por separado'),
        content: Text(
          'Tu carrito tiene $inCart. Para agregar $adding, vacía el carrito '
          'o finaliza primero ese pedido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Volver'),
          ),
          TextButton(
            key: const ValueKey('commerce_replace_cart_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Vaciar y agregar'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _addProduct(Product product) async {
    if (!product.isPurchasable) return;
    if (_cartMixesWith(product)) {
      final replace = await _confirmStartSeparateOrder(product);
      if (!replace || !mounted) return;
      setState(() {
        _selectedQuantities.clear();
        _selectedProductSnapshots.clear();
      });
    }
    setState(() {
      _selectedProductSnapshots[product.id] = product;
      final currentQuantity = _selectedQuantities[product.id] ?? 0;
      if (product.type.isService) {
        _selectedQuantities[product.id] = 1;
        return;
      }
      _selectedQuantities[product.id] = currentQuantity + 1;
    });
  }

  void _removeProduct(Product product) {
    setState(() {
      final currentQuantity = _selectedQuantities[product.id] ?? 0;
      if (currentQuantity <= 1) {
        _selectedQuantities.remove(product.id);
        _selectedProductSnapshots.remove(product.id);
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
      final checkoutResult = await Navigator.of(context)
          .push<OrderCheckoutResult>(
            MaterialPageRoute<OrderCheckoutResult>(
              builder: (_) => CheckoutPage(
                commerce: widget.commerce,
                lines: lines,
                orderIdToUpdate: widget.orderIdToUpdate,
                orderVersionToUpdate: widget.orderVersionToUpdate,
                onCartChanged: _syncCartFromCheckout,
              ),
            ),
          );
      if (!mounted || checkoutResult == null) return;

      setState(() {
        _selectedQuantities.clear();
        _selectedProductSnapshots.clear();
      });

      ref.invalidate(ordersHistoryViewModelProvider);
      if (_isUpdatingOrder) {
        ref.invalidate(orderDetailProvider(widget.orderIdToUpdate!.trim()));
      }

      if (_isUpdatingOrder) {
        AppToast.show(
          context,
          type: AppToastType.success,
          message: 'Los productos se agregaron correctamente a tu pedido.',
        );
        Navigator.of(context).pop();
        return;
      }

      final confirmation = checkoutResult.confirmation;
      if (confirmation == null) return;

      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => OrderConfirmationPage(order: confirmation),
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

  String _selectedItemsSummaryLabel(List<Product> products) {
    final typeById = <String, CatalogItemType>{
      for (final product in _selectedProductSnapshots.values)
        product.id: product.type,
      for (final product in products) product.id: product.type,
    };
    var selectedProducts = 0;
    var selectedServices = 0;

    for (final entry in _selectedQuantities.entries) {
      final quantity = entry.value;
      if (quantity <= 0) continue;
      final type = typeById[entry.key];
      if (type == null) continue;
      if (type.isService) {
        selectedServices += quantity;
      } else {
        selectedProducts += quantity;
      }
    }

    if (selectedProducts > 0 && selectedServices > 0) {
      final productsLabel = selectedProducts == 1 ? 'producto' : 'productos';
      final servicesLabel = selectedServices == 1 ? 'servicio' : 'servicios';
      return '$selectedProducts $productsLabel + $selectedServices $servicesLabel';
    }
    if (selectedServices > 0) {
      // No appointment or capacity is reserved (F01/F05): say "servicio".
      final servicesWord = selectedServices == 1 ? 'servicio' : 'servicios';
      final selectedWord = selectedServices == 1
          ? 'seleccionado'
          : 'seleccionados';
      return '$selectedServices $servicesWord $selectedWord';
    }
    return _selectedItemsLabel(selectedProducts);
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
        if (product.isVisibleInCustomerCatalog &&
            _selectedTypeFilter.matches(product))
          product,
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

  Future<void> _showProductDetailsDialog(
    BuildContext context,
    Product product,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) => _ProductDetailsDialog(product: product),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.commerce.isOpen) {
      return _buildClosedCommerceScaffold(context, commerce: widget.commerce);
    }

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

  Widget _buildClosedCommerceScaffold(
    BuildContext context, {
    required Commerce commerce,
  }) {
    return Scaffold(
      appBar: AppBar(title: Text(commerce.name)),
      body: AppGradientSurface(
        child: AppScrollableState(
          horizontalPadding: AppInsets.messageHorizontal,
          child: Text(
            'Este comercio está cerrado en este momento.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }

  Widget _buildMaterial(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Product>> productsState, {
    required Commerce commerce,
  }) {
    final theme = Theme.of(context);
    final products = productsState.valueOrNull;
    final selectedUnits = _selectedUnitsCount;
    final selectedTotal = products == null ? 0.0 : _selectedTotal(products);
    final selectedCurrency = products == null || products.isEmpty
        ? 'PYG'
        : products.first.currency;
    final unavailableSelectionCount = products == null
        ? 0
        : _unavailableSelectionCount(products);
    final baseSelectedLabel = products == null
        ? _selectedItemsLabel(selectedUnits)
        : _selectedItemsSummaryLabel(products);
    final selectedLabel = unavailableSelectionCount == 0
        ? baseSelectedLabel
        : '$baseSelectedLabel · $unavailableSelectionCount no disponible${unavailableSelectionCount == 1 ? '' : 's'}';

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
                  Text(selectedLabel, style: theme.textTheme.titleSmall),

                  Text(
                    // Catalog prices only: the order total (envío incluido) is
                    // quoted by the API in checkout.
                    'Productos: ${CurrencyFormatter.format(selectedTotal, selectedCurrency)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                ),
                child: _isNavigatingToCheckout
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            theme.colorScheme.onPrimary,
                          ),
                        ),
                      )
                    : Text(
                        unavailableSelectionCount > 0
                            ? 'Revisar carrito'
                            : _isUpdatingOrder
                            ? 'Agregar al pedido'
                            : 'Ver resumen del pedido',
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

  Widget _surfaceSection(
    BuildContext context, {
    required Widget child,
    Color? color,
    EdgeInsetsGeometry padding = AppInsets.card,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: color ?? scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(padding: padding, child: child),
    );
  }

  Widget _buildProductList(
    BuildContext context, {
    required Commerce commerce,
    required List<Product> visibleProducts,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final trimmedQuery = _searchQuery.trim();
    final hasQuery = trimmedQuery.isNotEmpty;
    final showNoResults = visibleProducts.isEmpty;
    final itemCount = showNoResults ? 3 : visibleProducts.length + 2;
    final categoryLabel = categoryPresentationLabel(commerce.category ?? '');
    final descriptionLabel = commerce.description?.trim();
    final hasCommerceDescription =
        descriptionLabel != null && descriptionLabel.isNotEmpty;

    return ListView.separated(
      key: const ValueKey('commerce_product_list'),
      padding: appKeyboardAwareScrollPadding(context, AppInsets.listPage),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
      itemBuilder: (context, index) {
        if (index == 0) {
          return _surfaceSection(
            context,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CommerceSummaryLogo(imageUrl: commerce.imageUrl),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(commerce.name, style: theme.textTheme.titleLarge),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        categoryLabel,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (hasCommerceDescription) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          descriptionLabel,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          AppIconLabelPill(
                            icon: Icons.schedule_outlined,
                            label: '~${commerce.deliveryMinutes} min',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        if (index == 1) {
          return _surfaceSection(
            context,
            padding: AppInsets.cardCompact,
            child: Column(
              children: [
                Material(
                  color: scheme.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.medium),
                    side: BorderSide(color: scheme.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_outlined,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: AppFocusScrollField(
                            child: TextField(
                              key: const ValueKey(
                                'commerce_products_search_input',
                              ),
                              controller: _searchController,
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                hintText: 'Buscar productos o servicios',
                                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              style: theme.textTheme.bodyLarge,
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
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (
                        var index = 0;
                        index < _CatalogTypeFilter.values.length;
                        index++
                      ) ...[
                        if (index > 0) const SizedBox(width: AppSpacing.sm),
                        ChoiceChip(
                          key: ValueKey(
                            'commerce_filter_${_CatalogTypeFilter.values[index].name}',
                          ),
                          label: Text(_CatalogTypeFilter.values[index].label),
                          selected:
                              _selectedTypeFilter ==
                              _CatalogTypeFilter.values[index],
                          onSelected: (selected) {
                            if (!selected) return;
                            _selectTypeFilter(_CatalogTypeFilter.values[index]);
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        if (showNoResults) {
          return _surfaceSection(
            context,
            padding: AppInsets.cardCompact,
            child: Text(
              _emptyStateMessage(query: trimmedQuery),
              style: theme.textTheme.bodyMedium,
            ),
          );
        }

        final product = visibleProducts[index - 2];
        final quantity = _quantityFor(product);
        final metadataDescription = product.metadataDescription?.trim();
        final productDescription = product.description.trim();
        final previewDescription =
            metadataDescription != null && metadataDescription.isNotEmpty
            ? metadataDescription
            : productDescription;
        final itemColor = !product.isPurchasable
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.72)
            : quantity > 0
            ? scheme.primaryContainer.withValues(alpha: 0.45)
            : scheme.surface;
        final itemBorderColor = !product.isPurchasable
            ? scheme.outline
            : quantity > 0
            ? scheme.primary.withValues(alpha: 0.32)
            : scheme.outlineVariant;

        return Material(
          color: itemColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.medium),
            side: BorderSide(color: itemBorderColor),
          ),
          child: InkWell(
            key: ValueKey('product_card_${product.id}'),
            borderRadius: BorderRadius.circular(AppRadii.medium),
            onTap: () => _showProductDetailsDialog(context, product),
            child: Padding(
              padding: AppInsets.cardCompact,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ProductImageThumbnail(
                        imageUrl: product.imageUrl,
                        type: product.type,
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                product.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.xs,
                              children: [
                                AppPill(
                                  borderColor: scheme.outlineVariant,
                                  child: Text(
                                    product.type.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                                _ProductAvailabilityPill(product: product),
                              ],
                            ),
                            if (previewDescription.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.sm),
                              _DescriptionPreviewText(
                                text: previewDescription,
                                maxLines: 2,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            if (product.type.isService) ...[
                              const SizedBox(height: AppSpacing.sm),
                              _ServiceMetaPills(product: product),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _CatalogItemFooter(
                    product: product,
                    quantity: quantity,
                    priceText: CurrencyFormatter.format(
                      product.price,
                      product.currency,
                    ),
                    onAdd: () => _addProduct(product),
                    onRemove: () => _removeProduct(product),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CatalogItemFooter extends StatelessWidget {
  const _CatalogItemFooter({
    required this.product,
    required this.quantity,
    required this.priceText,
    required this.onAdd,
    required this.onRemove,
  });

  final Product product;
  final int quantity;
  final String priceText;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final selector = _ItemSelector(
      product: product,
      quantity: quantity,
      onAdd: onAdd,
      onRemove: onRemove,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600) {
          return Row(
            children: [
              Expanded(
                child: Text(priceText, style: theme.textTheme.titleSmall),
              ),
              const SizedBox(width: AppSpacing.lg),
              SizedBox(width: 280, child: selector),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(priceText, style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.md),
            selector,
          ],
        );
      },
    );
  }
}

class _ProductAvailabilityPill extends StatelessWidget {
  const _ProductAvailabilityPill({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (
      backgroundColor,
      foregroundColor,
    ) = switch (product.availabilityStatus) {
      ProductAvailabilityStatus.available => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      ProductAvailabilityStatus.paused => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      ProductAvailabilityStatus.outOfStock => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      ProductAvailabilityStatus.inactive => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };

    return AppPill(
      key: ValueKey('availability_${product.id}'),
      color: backgroundColor,
      child: Text(
        product.availabilityStatus.label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DescriptionPreviewText extends StatelessWidget {
  const _DescriptionPreviewText({
    required this.text,
    this.style,
    this.maxLines = 1,
  });

  final String text;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final value = text.trim();
    if (value.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        value,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

class _ProductDetailsDialog extends StatelessWidget {
  const _ProductDetailsDialog({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final metadataDescription = product.metadataDescription?.trim();
    final productDescription = product.description.trim();
    final description =
        metadataDescription != null && metadataDescription.isNotEmpty
        ? metadataDescription
        : productDescription.isEmpty
        ? '-'
        : productDescription;
    final imageUrl = product.imageUrl?.trim();
    final category = product.category?.trim();
    final serviceMode = product.hasExplicitServiceMode
        ? product.serviceModeLabel
        : '-';

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(product.name),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: _ProductImageThumbnail(
                  imageUrl: imageUrl,
                  type: product.type,
                  size: 120,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _ProductAvailabilityNotice(product: product),
              const SizedBox(height: AppSpacing.lg),
              _ProductDetailField(label: 'Tipo', value: product.type.label),
              _ProductDetailField(
                label: 'Estado',
                value: product.availabilityStatus.label,
              ),
              _ProductDetailField(
                label: 'Categoría',
                value: category == null || category.isEmpty ? '-' : category,
              ),
              _ProductDetailField(
                label: product.type.isService
                    ? 'Dónde se realiza'
                    : 'Modalidad',
                value: serviceMode,
              ),
              _ProductDetailField(label: 'Descripción', value: description),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ProductDetailField(
                      label: 'Precio',
                      value: CurrencyFormatter.format(
                        product.price,
                        product.currency,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: _ProductDetailField(
                      label: 'Moneda',
                      value: product.currency,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _ProductAvailabilityNotice extends StatelessWidget {
  const _ProductAvailabilityNotice({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final backgroundColor = product.isPurchasable
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foregroundColor = product.isPurchasable
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;

    return Container(
      key: ValueKey('product_details_availability_${product.id}'),
      width: double.infinity,
      padding: AppInsets.cardCompact,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadii.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            product.availabilityStatus.label,
            style: theme.textTheme.titleSmall?.copyWith(color: foregroundColor),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            product.availabilityStatus.customerDescription,
            style: theme.textTheme.bodySmall?.copyWith(color: foregroundColor),
          ),
        ],
      ),
    );
  }
}

class _ProductDetailField extends StatelessWidget {
  const _ProductDetailField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(value, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _ServiceMetaPills extends StatelessWidget {
  const _ServiceMetaPills({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final duration = product.serviceDurationMinutes;
    final requiresAppointment = product.serviceRequiresAppointment;

    final chips = <Widget>[];
    chips.add(_ServiceModePill(mode: product.serviceMode));
    if (duration != null && duration > 0) {
      chips.add(
        _ServiceInfoPill(icon: Icons.schedule_outlined, label: '$duration min'),
      );
    }
    if (requiresAppointment != null) {
      chips.add(
        _ServiceInfoPill(
          icon: requiresAppointment
              ? Icons.event_available_rounded
              : Icons.event_busy_rounded,
          label: requiresAppointment ? 'Con cita' : 'Sin cita previa',
        ),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();

    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }
}

class _ServiceModePill extends StatelessWidget {
  const _ServiceModePill({required this.mode});

  final ServiceMode mode;

  @override
  Widget build(BuildContext context) {
    return _ServiceInfoPill(
      icon: switch (mode) {
        ServiceMode.delivery => Icons.home_repair_service_rounded,
        ServiceMode.local => Icons.storefront_rounded,
        ServiceMode.both => Icons.compare_arrows_rounded,
        ServiceMode.invalid => Icons.block_rounded,
      },
      label: mode.serviceLabel,
    );
  }
}

class _ServiceInfoPill extends StatelessWidget {
  const _ServiceInfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 170),
      child: AppPill(
        borderColor: theme.colorScheme.outlineVariant,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemSelector extends StatelessWidget {
  const _ItemSelector({
    required this.product,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  final Product product;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final primaryActionStyle = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
    final secondaryActionStyle = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      textStyle: theme.textTheme.labelLarge,
    );

    if (!product.isPurchasable) {
      if (quantity > 0) {
        return OutlinedButton.icon(
          key: ValueKey('remove_unavailable_product_${product.id}'),
          onPressed: onRemove,
          style: secondaryActionStyle,
          icon: const Icon(Icons.remove_shopping_cart_outlined, size: 20),
          label: const Text('Quitar del carrito'),
        );
      }

      return OutlinedButton.icon(
        key: ValueKey('unavailable_product_${product.id}'),
        onPressed: null,
        style: secondaryActionStyle,
        icon: const Icon(Icons.block_rounded, size: 20),
        label: Text(product.availabilityStatus.label),
      );
    }

    if (product.type.isService) {
      if (quantity == 0) {
        return FilledButton.icon(
          key: ValueKey('add_product_${product.id}'),
          onPressed: onAdd,
          style: primaryActionStyle,
          icon: const Icon(Icons.calendar_month_outlined, size: 22),
          label: const Text('Agregar servicio'),
        );
      }

      return FilledButton.icon(
        key: ValueKey('decrease_product_${product.id}'),
        onPressed: onRemove,
        style: primaryActionStyle,
        icon: const Icon(Icons.check_circle_outline_rounded, size: 22),
        label: const Text('Servicio agregado'),
      );
    }

    if (quantity == 0) {
      return FilledButton.icon(
        key: ValueKey('add_product_${product.id}'),
        onPressed: onAdd,
        style: primaryActionStyle,
        icon: const Icon(Icons.add_shopping_cart_rounded, size: 22),
        label: const Text('Agregar al carrito'),
      );
    }

    return Material(
      color: scheme.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            IconButton(
              key: ValueKey('decrease_product_${product.id}'),
              tooltip: 'Quitar ${product.name}',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onRemove,
              color: scheme.onPrimary,
              icon: const Icon(Icons.remove_rounded, size: 24),
            ),
            Expanded(
              child: Text(
                '$quantity en el carrito',
                key: ValueKey('quantity_product_${product.id}'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: scheme.onPrimary,
                ),
              ),
            ),
            IconButton(
              key: ValueKey('increase_product_${product.id}'),
              tooltip: 'Agregar ${product.name}',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onAdd,
              color: scheme.onPrimary,
              icon: const Icon(Icons.add_rounded, size: 24),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductImageThumbnail extends StatelessWidget {
  const _ProductImageThumbnail({
    this.imageUrl,
    required this.type,
    this.size = 72,
  });

  final String? imageUrl;
  final CatalogItemType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return _ProductImageThumbnailFallback(type: type, size: size);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.network(
        trimmedImageUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return AppShimmerPlaceholder(
            width: size,
            height: size,
            borderRadius: const BorderRadius.all(Radius.circular(14)),
          );
        },
        errorBuilder: (_, _, _) =>
            _ProductImageThumbnailFallback(type: type, size: size),
      ),
    );
  }
}

class _ProductImageThumbnailFallback extends StatelessWidget {
  const _ProductImageThumbnailFallback({required this.type, this.size = 72});

  final CatalogItemType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: scheme.surfaceContainerHighest,
      ),
      child: Icon(
        type.isService ? Icons.handyman_outlined : Icons.fastfood_outlined,
        color: scheme.onSurfaceVariant,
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: scheme.surfaceContainerHighest,
      ),
      child: Icon(Icons.storefront_outlined, color: scheme.primary, size: 26),
    );
  }
}
