import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/ui/promo_models.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
import '../../../../core/widgets/promo_widgets.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../viewmodels/catalog_viewmodel.dart';
import '../viewmodels/home_product_search_viewmodel.dart';
import 'commerce_page.dart';

enum _SearchDeliveryFilter {
  any('Todos'),
  upTo15('≤15 min', 15),
  upTo20('≤20 min', 20),
  upTo30('≤30 min', 30),
  upTo45('≤45 min', 45),
  upTo60('≤60 min', 60);

  const _SearchDeliveryFilter(this.label, [this.maxMinutes]);

  final String label;
  final int? maxMinutes;

  bool matches(Commerce commerce) {
    final limit = maxMinutes;
    return limit == null || commerce.deliveryMinutes <= limit;
  }
}

enum _SearchRatingFilter {
  any('Todas'),
  atLeast30('3.0+', 3.0),
  atLeast35('3.5+', 3.5),
  atLeast40('4.0+', 4.0),
  atLeast45('4.5+', 4.5);

  const _SearchRatingFilter(this.label, [this.minimumRating]);

  final String label;
  final double? minimumRating;

  bool matches(Commerce commerce) {
    final threshold = minimumRating;
    return threshold == null || commerce.rating >= threshold;
  }
}

class HomeSearchPage extends ConsumerStatefulWidget {
  const HomeSearchPage({
    super.key,
    this.initialQuery = '',
    this.servicesOnly = false,
  });

  final String initialQuery;
  final bool servicesOnly;

  @override
  ConsumerState<HomeSearchPage> createState() => _HomeSearchPageState();
}

class _HomeSearchPageState extends ConsumerState<HomeSearchPage> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  String _searchQuery = '';
  String? _selectedCategoryFilter;
  _SearchDeliveryFilter _selectedDeliveryFilter = _SearchDeliveryFilter.any;
  _SearchRatingFilter _selectedRatingFilter = _SearchRatingFilter.any;

  @override
  void initState() {
    super.initState();
    _searchQuery = widget.initialQuery.trim();
    _searchController = TextEditingController(text: _searchQuery)
      ..addListener(_onSearchChanged);
    _searchFocusNode = FocusNode();

    if (!widget.servicesOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _searchFocusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final nextQuery = _searchController.text;
    if (nextQuery == _searchQuery) return;
    final shouldResetFilters =
        nextQuery.trim().isEmpty && _searchQuery.trim().isNotEmpty;

    setState(() {
      _searchQuery = nextQuery;
      if (shouldResetFilters) _resetFilters();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.requestFocus();
  }

  void _resetFilters() {
    _selectedCategoryFilter = null;
    _selectedDeliveryFilter = _SearchDeliveryFilter.any;
    _selectedRatingFilter = _SearchRatingFilter.any;
  }

  void _selectCategoryFilter(String? category) {
    setState(() {
      _selectedCategoryFilter = category;
    });
  }

  void _selectDeliveryFilter(_SearchDeliveryFilter filter) {
    if (_selectedDeliveryFilter == filter) return;
    setState(() {
      _selectedDeliveryFilter = filter;
    });
  }

  void _selectRatingFilter(_SearchRatingFilter filter) {
    if (_selectedRatingFilter == filter) return;
    setState(() {
      _selectedRatingFilter = filter;
    });
  }

  List<Widget> _buildResultsSlivers(
    BuildContext context, {
    required AsyncValue<List<HomeProductSearchResult>> searchResultsState,
    required AsyncValue<List<HomeProductSearchResult>> searchIndexState,
    required List<Commerce>? availableCommerces,
    required String trimmedQuery,
  }) {
    return searchResultsState.when(
      loading: () => widget.servicesOnly
          ? const <Widget>[
              SliverPadding(
                padding: AppInsets.messageHorizontal,
                sliver: SliverToBoxAdapter(
                  child: AppShimmerPlaceholder(
                    width: double.infinity,
                    height: AppPromoSizes.servicesFiltersPlaceholder,
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.medium),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
              SliverPadding(
                padding: AppInsets.messageHorizontal,
                sliver: SliverToBoxAdapter(
                  child: AppShimmerPlaceholder(
                    width: double.infinity,
                    height: AppPromoSizes.heroPlaceholder,
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.medium),
                    ),
                  ),
                ),
              ),
            ]
          : const <Widget>[
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              ),
            ],
      error: (error, _) => <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          sliver: SliverToBoxAdapter(
            child: _MessageCard(
              message: _resolveCatalogErrorMessage(
                error,
                fallbackMessage: 'No se pudo buscar en el catálogo.',
              ),
            ),
          ),
        ),
      ],
      data: (results) {
        final contextualResults = widget.servicesOnly
            ? results.where((result) => result.product.type.isService).toList()
            : results;
        if (contextualResults.isEmpty) {
          return <Widget>[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              sliver: SliverToBoxAdapter(
                child: _MessageCard(
                  message: widget.servicesOnly
                      ? trimmedQuery.isEmpty
                            ? 'No hay servicios disponibles para explorar.'
                            : 'No encontramos servicios para "$trimmedQuery".'
                      : trimmedQuery.isEmpty
                      ? 'No hay productos o servicios disponibles para explorar.'
                      : 'No encontramos productos o servicios para "$trimmedQuery".',
                ),
              ),
            ),
          ];
        }

        final rawFilterUniverse = searchIndexState.valueOrNull ?? results;
        final filterUniverse = widget.servicesOnly
            ? rawFilterUniverse
                  .where((result) => result.product.type.isService)
                  .toList()
            : rawFilterUniverse;
        final categories = _searchCategoryFilters(
          filterUniverse,
          commerces: widget.servicesOnly ? null : availableCommerces,
        );
        final selectedCategory = _resolveCategoryFilter(
          _selectedCategoryFilter,
          categories,
        );
        final filteredResults = _applySearchFilters(
          contextualResults,
          category: selectedCategory,
          deliveryFilter: _selectedDeliveryFilter,
          ratingFilter: _selectedRatingFilter,
        );
        final hasActiveFilters =
            selectedCategory != null ||
            _selectedDeliveryFilter != _SearchDeliveryFilter.any ||
            _selectedRatingFilter != _SearchRatingFilter.any;

        return <Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverToBoxAdapter(
              child: _SearchFiltersCard(
                categories: categories,
                selectedCategory: selectedCategory,
                selectedDeliveryFilter: _selectedDeliveryFilter,
                selectedRatingFilter: _selectedRatingFilter,
                onCategorySelected: _selectCategoryFilter,
                onDeliveryFilterSelected: _selectDeliveryFilter,
                onRatingFilterSelected: _selectRatingFilter,
                onClearFilters: () => setState(_resetFilters),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
          if (widget.servicesOnly) ...[
            const SliverPadding(
              padding: AppInsets.messageHorizontal,
              sliver: SliverToBoxAdapter(
                child: PromoHeroCard(
                  key: ValueKey('services_offer_of_the_day'),
                  promo: PromoData(
                    id: 'services_daily_offer',
                    title: 'Oferta del día',
                    description:
                        'Revisa los servicios destacados disponibles hoy.',
                    type: PromoType.discount,
                  ),
                  icon: Icons.local_offer_rounded,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
            SliverPadding(
              padding: AppInsets.messageHorizontal,
              sliver: SliverToBoxAdapter(
                child: Text(
                  'Proveedores disponibles',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
          ],
          if (filteredResults.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              sliver: SliverToBoxAdapter(
                child: _MessageCard(
                  message: hasActiveFilters
                      ? trimmedQuery.isEmpty
                            ? 'No hay resultados con los filtros seleccionados.'
                            : 'No hay resultados para "$trimmedQuery" con esos filtros.'
                      : widget.servicesOnly
                      ? trimmedQuery.isEmpty
                            ? 'No hay servicios disponibles.'
                            : 'No encontramos servicios para "$trimmedQuery".'
                      : trimmedQuery.isEmpty
                      ? 'No hay productos o servicios disponibles.'
                      : 'No encontramos productos o servicios para "$trimmedQuery".',
                  actionLabel: hasActiveFilters ? 'Limpiar filtros' : null,
                  onAction: hasActiveFilters
                      ? () => setState(_resetFilters)
                      : null,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final result = filteredResults[index];
                  final isLast = index == filteredResults.length - 1;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: isLast ? 0 : AppSpacing.sm,
                    ),
                    child: _SearchResultItem(result: result),
                  );
                }, childCount: filteredResults.length),
              ),
            ),
        ];
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = _searchQuery.trim();
    final catalogState = ref.watch(catalogViewModelProvider);
    final searchIndexState = ref.watch(homeProductSearchIndexProvider);
    final searchResultsState = trimmedQuery.isEmpty
        ? searchIndexState
        : ref.watch(homeProductSearchProvider(trimmedQuery));

    return Scaffold(
      appBar: AppBar(title: Text(widget.servicesOnly ? 'Servicios' : 'Buscar')),
      body: AppGradientSurface(
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(
                child: _SearchInput(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  hasQuery: trimmedQuery.isNotEmpty,
                  onClear: _clearSearch,
                  servicesOnly: widget.servicesOnly,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
            ..._buildResultsSlivers(
              context,
              searchResultsState: searchResultsState,
              searchIndexState: searchIndexState,
              availableCommerces: catalogState.valueOrNull,
              trimmedQuery: trimmedQuery,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchInput extends StatelessWidget {
  const _SearchInput({
    required this.controller,
    required this.focusNode,
    required this.hasQuery,
    required this.onClear,
    required this.servicesOnly,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasQuery;
  final VoidCallback onClear;
  final bool servicesOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
                  key: const ValueKey('home_search_input'),
                  controller: controller,
                  focusNode: focusNode,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: servicesOnly
                        ? 'Buscar servicios'
                        : 'Buscar productos y servicios',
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
                key: const ValueKey('home_search_clear_button'),
                tooltip: 'Limpiar búsqueda',
                visualDensity: VisualDensity.compact,
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchFiltersCard extends StatelessWidget {
  const _SearchFiltersCard({
    required this.categories,
    required this.selectedCategory,
    required this.selectedDeliveryFilter,
    required this.selectedRatingFilter,
    required this.onCategorySelected,
    required this.onDeliveryFilterSelected,
    required this.onRatingFilterSelected,
    required this.onClearFilters,
  });

  final List<String> categories;
  final String? selectedCategory;
  final _SearchDeliveryFilter selectedDeliveryFilter;
  final _SearchRatingFilter selectedRatingFilter;
  final ValueChanged<String?> onCategorySelected;
  final ValueChanged<_SearchDeliveryFilter> onDeliveryFilterSelected;
  final ValueChanged<_SearchRatingFilter> onRatingFilterSelected;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasActiveFilters =
        selectedCategory != null ||
        selectedDeliveryFilter != _SearchDeliveryFilter.any ||
        selectedRatingFilter != _SearchRatingFilter.any;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: AppInsets.cardCompact,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Filtros', style: theme.textTheme.titleSmall),
                const Spacer(),
                if (hasActiveFilters)
                  TextButton(
                    onPressed: onClearFilters,
                    child: const Text('Limpiar'),
                  ),
              ],
            ),
            _FilterSectionLabel(text: 'Categoría'),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    key: const ValueKey('home_filter_category_all'),
                    label: const Text('Todas'),
                    selected: selectedCategory == null,
                    onSelected: (selected) {
                      if (!selected) return;
                      onCategorySelected(null);
                    },
                  ),
                  for (final category in categories) ...[
                    const SizedBox(width: AppSpacing.sm),
                    ChoiceChip(
                      key: ValueKey(
                        'home_filter_category_${_filterKey(category)}',
                      ),
                      label: Text(category),
                      selected: selectedCategory == category,
                      onSelected: (selected) {
                        if (!selected) return;
                        onCategorySelected(category);
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _FilterSectionLabel(text: 'Tiempo de entrega'),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (
                    var index = 0;
                    index < _SearchDeliveryFilter.values.length;
                    index++
                  ) ...[
                    if (index > 0) const SizedBox(width: AppSpacing.sm),
                    ChoiceChip(
                      key: ValueKey(
                        'home_filter_delivery_${_SearchDeliveryFilter.values[index].name}',
                      ),
                      label: Text(_SearchDeliveryFilter.values[index].label),
                      selected:
                          selectedDeliveryFilter ==
                          _SearchDeliveryFilter.values[index],
                      onSelected: (selected) {
                        if (!selected) return;
                        onDeliveryFilterSelected(
                          _SearchDeliveryFilter.values[index],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _FilterSectionLabel(text: 'Estrellas'),
            const SizedBox(height: AppSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (
                    var index = 0;
                    index < _SearchRatingFilter.values.length;
                    index++
                  ) ...[
                    if (index > 0) const SizedBox(width: AppSpacing.sm),
                    ChoiceChip(
                      key: ValueKey(
                        'home_filter_rating_${_SearchRatingFilter.values[index].name}',
                      ),
                      label: Text(_SearchRatingFilter.values[index].label),
                      selected:
                          selectedRatingFilter ==
                          _SearchRatingFilter.values[index],
                      onSelected: (selected) {
                        if (!selected) return;
                        onRatingFilterSelected(
                          _SearchRatingFilter.values[index],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSectionLabel extends StatelessWidget {
  const _FilterSectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _SearchResultItem extends StatelessWidget {
  const _SearchResultItem({required this.result});

  final HomeProductSearchResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final product = result.product;
    final commerce = result.commerce;
    final description = product.description.trim();
    final isOpen = commerce.isOpen;

    return Material(
      color: isOpen ? scheme.surface : scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        key: ValueKey('search_suggestion_${commerce.id}_${product.id}'),
        borderRadius: BorderRadius.circular(AppRadii.medium),
        onTap: isOpen
            ? () {
                FocusScope.of(context).unfocus();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CommercePage(
                      commerce: commerce,
                      openServicesOnly: product.type.isService,
                    ),
                  ),
                );
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              _ProductSearchAvatar(
                imageUrl: product.imageUrl,
                type: product.type,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            AppPill(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                                vertical: 2,
                              ),
                              child: Text(
                                product.type.label,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AppPill(
                              key: ValueKey(
                                'search_availability_${product.id}',
                              ),
                              color: product.isPurchasable
                                  ? scheme.primaryContainer
                                  : scheme.secondaryContainer,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                                vertical: 2,
                              ),
                              child: Text(
                                product.availabilityStatus.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: product.isPurchasable
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            commerce.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (!isOpen) ...[
                          const SizedBox(width: 6),
                          AppPill(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 2,
                            ),
                            child: Text(
                              'Cerrado',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(
                isOpen
                    ? Icons.arrow_outward_rounded
                    : Icons.lock_clock_outlined,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductSearchAvatar extends StatelessWidget {
  const _ProductSearchAvatar({this.imageUrl, required this.type});

  final String? imageUrl;
  final CatalogItemType type;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return _ProductSearchAvatarFallback(type: type);
    }

    return SizedBox(
      width: 48,
      height: 48,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          trimmedImageUrl,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return const AppShimmerPlaceholder(
              width: 48,
              height: 48,
              borderRadius: BorderRadius.all(Radius.circular(14)),
            );
          },
          errorBuilder: (_, _, _) => _ProductSearchAvatarFallback(type: type),
        ),
      ),
    );
  }
}

class _ProductSearchAvatarFallback extends StatelessWidget {
  const _ProductSearchAvatarFallback({required this.type});

  final CatalogItemType type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: scheme.surfaceContainerHighest,
      ),
      child: Icon(
        type.isService ? Icons.handyman_outlined : Icons.fastfood_outlined,
        color: scheme.onSurfaceVariant,
        size: 28,
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({this.message, this.actionLabel, this.onAction});

  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null && message!.trim().isNotEmpty)
              Text(message!, style: theme.textTheme.bodyMedium),
            if (actionLabel != null && onAction != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

List<String> _searchCategoryFilters(
  List<HomeProductSearchResult> results, {
  List<Commerce>? commerces,
}) {
  final seen = <String>{};
  final categories = <String>[];

  final commerceUniverse = commerces;
  if (commerceUniverse != null && commerceUniverse.isNotEmpty) {
    for (final commerce in commerceUniverse) {
      final category = _searchCategoryLabel(commerce);
      final normalized = _normalizeFilterValue(category);
      if (!seen.add(normalized)) continue;
      categories.add(category);
    }
  } else {
    for (final result in results) {
      final category = _searchCategoryLabel(result.commerce);
      final normalized = _normalizeFilterValue(category);
      if (!seen.add(normalized)) continue;
      categories.add(category);
    }
  }

  categories.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return categories;
}

String? _resolveCategoryFilter(String? selected, List<String> categories) {
  if (selected == null) return null;
  final normalizedSelected = _normalizeFilterValue(selected);

  for (final category in categories) {
    if (_normalizeFilterValue(category) == normalizedSelected) {
      return category;
    }
  }

  return null;
}

List<HomeProductSearchResult> _applySearchFilters(
  List<HomeProductSearchResult> results, {
  required String? category,
  required _SearchDeliveryFilter deliveryFilter,
  required _SearchRatingFilter ratingFilter,
}) {
  final normalizedCategory = category == null
      ? null
      : _normalizeFilterValue(category);

  return <HomeProductSearchResult>[
    for (final result in results)
      if (_matchesFilters(
        result,
        normalizedCategory: normalizedCategory,
        deliveryFilter: deliveryFilter,
        ratingFilter: ratingFilter,
      ))
        result,
  ];
}

bool _matchesFilters(
  HomeProductSearchResult result, {
  required String? normalizedCategory,
  required _SearchDeliveryFilter deliveryFilter,
  required _SearchRatingFilter ratingFilter,
}) {
  final commerce = result.commerce;
  final categoryMatch =
      normalizedCategory == null ||
      _normalizeFilterValue(_searchCategoryLabel(commerce)) ==
          normalizedCategory;

  return categoryMatch &&
      deliveryFilter.matches(commerce) &&
      ratingFilter.matches(commerce);
}

String _searchCategoryLabel(Commerce commerce) {
  final category = commerce.category.trim();
  if (category.isEmpty) return 'General';
  return category;
}

String _normalizeFilterValue(String value) {
  return value.trim().toLowerCase();
}

String _filterKey(String value) {
  final normalized = _normalizeFilterValue(
    value,
  ).replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  return normalized.isEmpty ? 'general' : normalized;
}

String _resolveCatalogErrorMessage(
  Object error, {
  required String fallbackMessage,
}) {
  if (error is CatalogException) {
    final message = error.message.trim();
    if (message.isNotEmpty) return message;
  }
  return fallbackMessage;
}
