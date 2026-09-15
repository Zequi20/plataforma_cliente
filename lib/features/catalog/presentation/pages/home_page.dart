import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/ui/promo_models.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
import '../../../../core/widgets/promo_widgets.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';
import '../../../orders/presentation/pages/order_history_page.dart';
import '../../../orders/presentation/pages/custom_delivery_page.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../viewmodels/catalog_viewmodel.dart';
import '../viewmodels/home_product_search_viewmodel.dart';
import 'commerce_page.dart';
import 'home_search_page.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userEmail = ref.watch(
      authViewModelProvider.select((state) => state.user?.email ?? ''),
    );
    final catalogState = ref.watch(catalogViewModelProvider);

    Future<void> refreshCatalog() async {
      await ref.read(catalogViewModelProvider.notifier).refresh();
      ref.invalidate(homeProductSearchIndexProvider);
    }

    return _HomeScaffold(
      userEmail: userEmail,
      catalogState: catalogState,
      onLogout: () => ref.read(authViewModelProvider.notifier).logout(),
      onRefresh: refreshCatalog,
      onOpenOrderHistory: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const OrderHistoryPage()),
        );
      },
      onOpenCustomDelivery: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CustomDeliveryPage()),
        );
      },
      onOpenSearchPage: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const HomeSearchPage()));
      },
      onOpenServices: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const HomeSearchPage(servicesOnly: true),
          ),
        );
      },
    );
  }
}

class _HomeScaffold extends StatelessWidget {
  const _HomeScaffold({
    required this.userEmail,
    required this.catalogState,
    required this.onLogout,
    required this.onRefresh,
    required this.onOpenOrderHistory,
    required this.onOpenSearchPage,
    required this.onOpenCustomDelivery,
    required this.onOpenServices,
  });

  final String userEmail;
  final AsyncValue<List<Commerce>> catalogState;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenOrderHistory;
  final VoidCallback onOpenSearchPage;
  final VoidCallback onOpenCustomDelivery;
  final VoidCallback onOpenServices;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppGradientSurface(
        useSafeArea: false,
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: CustomScrollView(
            key: const ValueKey('home_commerce_list'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _HomeAppBar(
                userEmail: userEmail,
                onLogout: onLogout,
                onOpenOrderHistory: onOpenOrderHistory,
                onOpenSearchPage: onOpenSearchPage,
              ),
              SliverToBoxAdapter(
                child: _HomeDiscoveryContent(
                  onOpenSearchPage: onOpenSearchPage,
                  onOpenCustomDelivery: onOpenCustomDelivery,
                  onOpenServices: onOpenServices,
                ),
              ),
              _CatalogBody(catalogState: catalogState),
            ],
          ),
        ),
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).height >= 700
          ? NavigationBar(
              selectedIndex: 0,
              onDestinationSelected: (index) {
                if (index == 1) onOpenSearchPage();
                if (index == 2) onOpenOrderHistory();
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Inicio',
                ),
                NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon: Icon(Icons.explore_rounded),
                  label: 'Explorar',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long_rounded),
                  label: 'Pedidos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: 'Cuenta',
                ),
              ],
            )
          : null,
    );
  }
}

class _HomeAppBar extends StatelessWidget {
  const _HomeAppBar({
    required this.userEmail,
    required this.onLogout,
    required this.onOpenOrderHistory,
    required this.onOpenSearchPage,
  });

  final String userEmail;
  final VoidCallback onLogout;
  final VoidCallback onOpenOrderHistory;
  final VoidCallback onOpenSearchPage;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      expandedHeight: 208,
      // The greeting below is the page heading on larger screens; retain the
      // compact title on small layouts where the bottom bar is intentionally hidden.
      title: MediaQuery.sizeOf(context).height < 700
          ? const Text('Inicio')
          : const SizedBox.shrink(),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.only(top: kToolbarHeight, bottom: 72),
            child: _WelcomeIntro(email: userEmail),
          ),
        ),
      ),
      bottom: _HomeSearchBar(onOpenSearchPage: onOpenSearchPage),
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const ValueKey('open_order_history_button'),
          tooltip: 'Pedidos',
          onPressed: onOpenOrderHistory,
          icon: const Icon(Icons.receipt_long_outlined),
        ),
        IconButton(
          tooltip: 'Cerrar sesión',
          onPressed: onLogout,
          icon: const Icon(Icons.logout_outlined),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _WelcomeIntro extends StatelessWidget {
  const _WelcomeIntro({required this.email});

  final String email;

  String capitalize(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1).toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstName = _firstNameFromEmail(email);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (email.isNotEmpty)
            Text(
              'Hola ${firstName.isEmpty ? 'de nuevo' : capitalize(firstName)}',
              style: theme.textTheme.headlineMedium,
            ),
          if (email.isNotEmpty) const SizedBox(height: AppSpacing.sm),
          Text(
            '¿Qué vas a pedir hoy?',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String _firstNameFromEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return '';
    final prefix = trimmed.split('@').first;
    if (prefix.isEmpty) return '';
    final normalized = prefix.replaceAll(RegExp(r'[^a-zA-Z0-9]'), ' ').trim();
    if (normalized.isEmpty) return '';
    return normalized.split(' ').first;
  }
}

class _HomeDiscoveryContent extends StatelessWidget {
  const _HomeDiscoveryContent({
    required this.onOpenSearchPage,
    required this.onOpenCustomDelivery,
    required this.onOpenServices,
  });

  final VoidCallback onOpenSearchPage;
  final VoidCallback onOpenCustomDelivery;
  final VoidCallback onOpenServices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey('open_custom_delivery_button'),
            onPressed: onOpenCustomDelivery,
            icon: const Icon(Icons.delivery_dining_outlined),
            label: const Text('Pedir de cualquier lugar'),
          ),
          if (MediaQuery.sizeOf(context).height >= 700) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Explora por categoría', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 86,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  const _HomeCategoryShortcut(
                    icon: Icons.restaurant_rounded,
                    label: 'Comida',
                  ),
                  const _HomeCategoryShortcut(
                    icon: Icons.local_grocery_store_rounded,
                    label: 'Supermercado',
                  ),
                  const _HomeCategoryShortcut(
                    icon: Icons.spa_rounded,
                    label: 'Bienestar',
                  ),
                  _HomeCategoryShortcut(
                    icon: Icons.build_rounded,
                    label: 'Servicios',
                    onTap: onOpenServices,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            PromoBanner(
              key: const ValueKey('home_primary_promo'),
              promo: const PromoData(
                id: 'home_primary_offer',
                title: 'Beneficios para tu próximo pedido',
                description: 'Descubre las opciones disponibles cerca de ti.',
                ctaLabel: 'Explorar comercios',
                type: PromoType.benefit,
                action: PromoAction(
                  type: PromoActionType.screen,
                  value: 'search',
                ),
              ),
              variant: PromoBannerVariant.primary,
              onTap: onOpenSearchPage,
            ),
          ],
        ],
      ),
    );
  }
}

class _HomeSearchButton extends StatelessWidget {
  const _HomeSearchButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        key: const ValueKey('open_home_search_page_button'),
        borderRadius: BorderRadius.circular(AppRadii.medium),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                Icons.search_outlined,
                color: scheme.onSurfaceVariant,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Buscar productos y servicios',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                color: scheme.onSurfaceVariant,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeSearchBar extends StatelessWidget implements PreferredSizeWidget {
  const _HomeSearchBar({required this.onOpenSearchPage});

  final VoidCallback onOpenSearchPage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('home_pinned_search_header'),
      color: scheme.surface,
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: _HomeSearchButton(onTap: onOpenSearchPage),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(72);
}

class _HomeCategoryShortcut extends StatelessWidget {
  const _HomeCategoryShortcut({
    required this.icon,
    required this.label,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.md),
      child: Semantics(
        button: onTap != null,
        label: label,
        child: InkWell(
          key: ValueKey('home_category_${label.toLowerCase()}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.large),
          child: SizedBox(
            width: 76,
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadii.large),
                  ),
                  child: Icon(icon, color: scheme.primary, size: 26),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogBody extends StatelessWidget {
  const _CatalogBody({required this.catalogState});

  final AsyncValue<List<Commerce>> catalogState;

  @override
  Widget build(BuildContext context) {
    return catalogState.when(
      loading: () => const _LoadingList(),
      error: (error, _) => _MessageList(
        message: _resolveCatalogErrorMessage(
          error,
          fallbackMessage: 'Ocurrió un error al cargar comercios.',
        ),
      ),
      data: (commerces) {
        if (commerces.isEmpty) {
          return const _MessageList(message: 'No hay comercios disponibles.');
        }
        return _CommerceList(commerces: commerces);
      },
    );
  }
}

enum _CommerceDeliveryFilter {
  any('Todos'),
  upTo20('≤20 min', 20),
  upTo30('≤30 min', 30),
  upTo45('≤45 min', 45);

  const _CommerceDeliveryFilter(this.label, [this.maxMinutes]);

  final String label;
  final int? maxMinutes;

  bool matches(Commerce commerce) {
    final limit = maxMinutes;
    return limit == null || commerce.deliveryMinutes <= limit;
  }
}

enum _CommerceRatingFilter {
  any('Todas'),
  atLeast40('4.0+', 4.0),
  atLeast45('4.5+', 4.5);

  const _CommerceRatingFilter(this.label, [this.minimumRating]);
  final String label;
  final double? minimumRating;

  bool matches(Commerce commerce) {
    final threshold = minimumRating;
    return threshold == null || commerce.rating >= threshold;
  }
}

enum _CommerceSortOption {
  recommended('Recomendados'),
  ratingDesc('Mejor puntuados'),
  deliveryAsc('Entrega más rápida'),
  nameAsc('Nombre A-Z');

  const _CommerceSortOption(this.label);

  final String label;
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

class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return const SliverFillRemaining(
      hasScrollBody: false,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: AppInsets.messageHorizontal,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }
}

class _CommerceList extends StatefulWidget {
  const _CommerceList({required this.commerces});

  final List<Commerce> commerces;

  @override
  State<_CommerceList> createState() => _CommerceListState();
}

class _CommerceListState extends State<_CommerceList> {
  String? _selectedCategoryFilter;
  _CommerceDeliveryFilter _selectedDeliveryFilter = _CommerceDeliveryFilter.any;
  _CommerceRatingFilter _selectedRatingFilter = _CommerceRatingFilter.any;
  _CommerceSortOption _selectedSortOption = _CommerceSortOption.recommended;
  bool _filtersExpanded = false;

  void _resetFilters() {
    setState(() {
      _selectedCategoryFilter = null;
      _selectedDeliveryFilter = _CommerceDeliveryFilter.any;
      _selectedRatingFilter = _CommerceRatingFilter.any;
      _selectedSortOption = _CommerceSortOption.recommended;
    });
  }

  List<Commerce> _visibleCommerces(
    List<Commerce> commerces, {
    required String? selectedCategory,
  }) {
    final normalizedCategory = selectedCategory == null
        ? null
        : _normalizeFilterValue(selectedCategory);
    final filtered = <Commerce>[
      for (final commerce in commerces)
        if (_matchesCommerceFilters(
          commerce,
          normalizedCategory: normalizedCategory,
          deliveryFilter: _selectedDeliveryFilter,
          ratingFilter: _selectedRatingFilter,
        ))
          commerce,
    ];

    if (_selectedSortOption == _CommerceSortOption.recommended) {
      return filtered;
    }

    filtered.sort((a, b) {
      switch (_selectedSortOption) {
        case _CommerceSortOption.recommended:
          return 0;
        case _CommerceSortOption.ratingDesc:
          final byRating = b.rating.compareTo(a.rating);
          if (byRating != 0) return byRating;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _CommerceSortOption.deliveryAsc:
          final byDelivery = a.deliveryMinutes.compareTo(b.deliveryMinutes);
          if (byDelivery != 0) return byDelivery;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _CommerceSortOption.nameAsc:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final categories = _commerceCategories(widget.commerces);
    final selectedCategory = _resolveCategoryFilter(
      _selectedCategoryFilter,
      categories,
    );
    final visibleCommerces = _visibleCommerces(
      widget.commerces,
      selectedCategory: selectedCategory,
    );
    final hasActiveFilters =
        selectedCategory != null ||
        _selectedDeliveryFilter != _CommerceDeliveryFilter.any ||
        _selectedRatingFilter != _CommerceRatingFilter.any ||
        _selectedSortOption != _CommerceSortOption.recommended;

    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _CommerceFiltersPanel(
              categories: categories,
              selectedCategory: selectedCategory,
              selectedDeliveryFilter: _selectedDeliveryFilter,
              selectedRatingFilter: _selectedRatingFilter,
              selectedSortOption: _selectedSortOption,
              isExpanded: _filtersExpanded,
              hasActiveFilters: hasActiveFilters,
              onCategorySelected: (nextCategory) {
                setState(() {
                  _selectedCategoryFilter = nextCategory;
                });
              },
              onDeliveryFilterSelected: (nextFilter) {
                setState(() {
                  _selectedDeliveryFilter = nextFilter;
                });
              },
              onRatingFilterSelected: (nextFilter) {
                setState(() {
                  _selectedRatingFilter = nextFilter;
                });
              },
              onSortOptionSelected: (nextSort) {
                setState(() {
                  _selectedSortOption = nextSort;
                });
              },
              onToggleExpanded: () {
                setState(() {
                  _filtersExpanded = !_filtersExpanded;
                });
              },
              onClearFilters: _resetFilters,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
        if (visibleCommerces.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverToBoxAdapter(
              child: _NoCommerceResultsCard(
                showClearAction: hasActiveFilters,
                onClear: hasActiveFilters ? _resetFilters : null,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                if (index.isOdd) {
                  return const SizedBox(height: AppSpacing.lg);
                }
                return _CommerceListItem(
                  commerce: visibleCommerces[index ~/ 2],
                );
              }, childCount: visibleCommerces.length * 2 - 1),
            ),
          ),
      ],
    );
  }
}

class _CommerceFiltersPanel extends StatelessWidget {
  const _CommerceFiltersPanel({
    required this.categories,
    required this.selectedCategory,
    required this.selectedDeliveryFilter,
    required this.selectedRatingFilter,
    required this.selectedSortOption,
    required this.isExpanded,
    required this.hasActiveFilters,
    required this.onCategorySelected,
    required this.onDeliveryFilterSelected,
    required this.onRatingFilterSelected,
    required this.onSortOptionSelected,
    required this.onToggleExpanded,
    required this.onClearFilters,
  });

  final List<String> categories;
  final String? selectedCategory;
  final _CommerceDeliveryFilter selectedDeliveryFilter;
  final _CommerceRatingFilter selectedRatingFilter;
  final _CommerceSortOption selectedSortOption;
  final bool isExpanded;
  final bool hasActiveFilters;
  final ValueChanged<String?> onCategorySelected;
  final ValueChanged<_CommerceDeliveryFilter> onDeliveryFilterSelected;
  final ValueChanged<_CommerceRatingFilter> onRatingFilterSelected;
  final ValueChanged<_CommerceSortOption> onSortOptionSelected;
  final VoidCallback onToggleExpanded;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeLabels = <String>[];
    if (selectedCategory != null) {
      activeLabels.add(selectedCategory!);
    }
    if (selectedDeliveryFilter != _CommerceDeliveryFilter.any) {
      activeLabels.add(selectedDeliveryFilter.label);
    }
    if (selectedRatingFilter != _CommerceRatingFilter.any) {
      activeLabels.add(selectedRatingFilter.label);
    }
    if (selectedSortOption != _CommerceSortOption.recommended) {
      activeLabels.add(selectedSortOption.label);
    }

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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Explorar comercios',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Filtrar y ordenar comercios disponibles.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  children: [
                    PopupMenuButton<_CommerceSortOption>(
                      key: const ValueKey('home_commerce_sort_dropdown'),
                      tooltip: 'Ordenar comercios',
                      onSelected: onSortOptionSelected,
                      itemBuilder: (context) => [
                        for (final option in _CommerceSortOption.values)
                          PopupMenuItem<_CommerceSortOption>(
                            value: option,
                            child: Text(option.label),
                          ),
                      ],
                      child: AppPill(
                        borderColor: scheme.outlineVariant,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.arrow_drop_down, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              selectedSortOption.label,
                              style: theme.textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    IconButton(
                      key: const ValueKey(
                        'home_commerce_filters_toggle_button',
                      ),
                      tooltip: isExpanded
                          ? 'Colapsar filtros'
                          : 'Expandir filtros',
                      visualDensity: VisualDensity.compact,
                      onPressed: onToggleExpanded,
                      icon: Icon(
                        isExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (!isExpanded && activeLabels.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final label in activeLabels)
                    AppPill(
                      borderColor: scheme.outlineVariant,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      child: Text(label, style: theme.textTheme.labelMedium),
                    ),
                ],
              ),
            ],
            if (isExpanded) ...[
              const SizedBox(height: AppSpacing.md),
              _CommerceFilterSectionLabel(text: 'Categoría'),
              const SizedBox(height: AppSpacing.xs),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      key: const ValueKey('home_commerce_filter_category_all'),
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
                          'home_commerce_filter_category_${_filterKey(category)}',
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
              _CommerceFilterSectionLabel(text: 'Tiempo de entrega'),
              const SizedBox(height: AppSpacing.xs),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (
                      var index = 0;
                      index < _CommerceDeliveryFilter.values.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: AppSpacing.sm),
                      ChoiceChip(
                        key: ValueKey(
                          'home_commerce_filter_delivery_${_CommerceDeliveryFilter.values[index].name}',
                        ),
                        label: Text(
                          _CommerceDeliveryFilter.values[index].label,
                        ),
                        selected:
                            selectedDeliveryFilter ==
                            _CommerceDeliveryFilter.values[index],
                        onSelected: (selected) {
                          if (!selected) return;
                          onDeliveryFilterSelected(
                            _CommerceDeliveryFilter.values[index],
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _CommerceFilterSectionLabel(text: 'Estrellas'),
              const SizedBox(height: AppSpacing.xs),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (
                      var index = 0;
                      index < _CommerceRatingFilter.values.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: AppSpacing.sm),
                      ChoiceChip(
                        key: ValueKey(
                          'home_commerce_filter_rating_${_CommerceRatingFilter.values[index].name}',
                        ),
                        label: Text(_CommerceRatingFilter.values[index].label),
                        selected:
                            selectedRatingFilter ==
                            _CommerceRatingFilter.values[index],
                        onSelected: (selected) {
                          if (!selected) return;
                          onRatingFilterSelected(
                            _CommerceRatingFilter.values[index],
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (hasActiveFilters) ...[
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const ValueKey('home_commerce_clear_filters_button'),
                  onPressed: onClearFilters,
                  child: const Text('Limpiar filtros'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CommerceFilterSectionLabel extends StatelessWidget {
  const _CommerceFilterSectionLabel({required this.text});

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

class _NoCommerceResultsCard extends StatelessWidget {
  const _NoCommerceResultsCard({
    required this.showClearAction,
    required this.onClear,
  });

  final bool showClearAction;
  final VoidCallback? onClear;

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
        padding: AppInsets.cardCompact,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'No hay comercios que coincidan con los filtros aplicados.',
              style: theme.textTheme.bodyMedium,
            ),
            if (showClearAction && onClear != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onClear,
                  child: const Text('Limpiar filtros'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

bool _matchesCommerceFilters(
  Commerce commerce, {
  required String? normalizedCategory,
  required _CommerceDeliveryFilter deliveryFilter,
  required _CommerceRatingFilter ratingFilter,
}) {
  final categoryMatches =
      normalizedCategory == null ||
      _normalizeFilterValue(_commerceCategoryLabel(commerce)) ==
          normalizedCategory;
  return categoryMatches &&
      deliveryFilter.matches(commerce) &&
      ratingFilter.matches(commerce);
}

List<String> _commerceCategories(List<Commerce> commerces) {
  final seen = <String>{};
  final categories = <String>[];
  for (final commerce in commerces) {
    final category = _commerceCategoryLabel(commerce);
    final normalized = _normalizeFilterValue(category);
    if (!seen.add(normalized)) continue;
    categories.add(category);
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

String _commerceCategoryLabel(Commerce commerce) {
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

class _CommerceListItem extends StatelessWidget {
  const _CommerceListItem({required this.commerce});

  final Commerce commerce;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categoryLabel = commerce.category.trim().isEmpty
        ? 'General'
        : commerce.category.trim();
    final descriptionLabel = commerce.description?.trim();
    final hasDescription =
        descriptionLabel != null && descriptionLabel.isNotEmpty;
    final isOpen = commerce.isOpen;

    return Material(
      color: isOpen ? scheme.surface : scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        key: ValueKey('commerce_${commerce.id}'),
        borderRadius: BorderRadius.circular(AppRadii.medium),
        onTap: isOpen
            ? () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CommercePage(commerce: commerce),
                  ),
                );
              }
            : null,
        child: Padding(
          padding: AppInsets.card,
          child: Row(
            children: [
              _CommerceAvatar(imageUrl: commerce.imageUrl),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            commerce.name,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (!isOpen) ...[
                          const SizedBox(width: AppSpacing.sm),
                          AppPill(
                            borderColor: scheme.outlineVariant,
                            padding: AppInsets.pillCompact,
                            child: Text(
                              'Cerrado',
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      categoryLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (hasDescription) ...[
                      const SizedBox(height: 2),
                      Text(
                        descriptionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        AppIconLabelPill(
                          icon: Icons.schedule_outlined,
                          label: '${commerce.deliveryMinutes} min',
                          padding: AppInsets.pillCompact,
                          gap: AppSpacing.xs,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        AppIconLabelPill(
                          icon: Icons.star_outline_rounded,
                          label: commerce.rating.toStringAsFixed(1),
                          padding: AppInsets.pillCompact,
                          gap: AppSpacing.xs,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                isOpen
                    ? Icons.chevron_right_rounded
                    : Icons.lock_clock_outlined,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommerceAvatar extends StatelessWidget {
  const _CommerceAvatar({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return const _CommerceAvatarFallback();
    }

    return SizedBox(
      width: 62,
      height: 62,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Image.network(
          trimmedImageUrl,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return const AppShimmerPlaceholder(
              width: 62,
              height: 62,
              borderRadius: BorderRadius.all(Radius.circular(18)),
            );
          },
          errorBuilder: (_, _, _) => const _CommerceAvatarFallback(),
        ),
      ),
    );
  }
}

class _CommerceAvatarFallback extends StatelessWidget {
  const _CommerceAvatarFallback();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: scheme.surfaceContainerHighest,
      ),
      child: Icon(Icons.storefront_outlined, color: scheme.primary, size: 28),
    );
  }
}
