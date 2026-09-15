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
import '../../../notifications/presentation/pages/notifications_page.dart';
import '../../../orders/presentation/pages/order_history_page.dart';
import '../../../orders/presentation/pages/custom_delivery_page.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../config/category_presentation_config.dart';
import '../models/category_option.dart';
import '../viewmodels/catalog_viewmodel.dart';
import '../viewmodels/category_options_provider.dart';
import '../viewmodels/home_product_search_viewmodel.dart';
import 'commerce_page.dart';
import 'explore_page.dart';
import 'home_search_page.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userEmail = ref.watch(
      authViewModelProvider.select((state) => state.user?.email ?? ''),
    );
    final catalogState = ref.watch(catalogViewModelProvider);
    final categoryOptions = ref.watch(
      categoryOptionsProvider.select((state) => state.valueOrNull),
    );

    Future<void> refreshCatalog() async {
      await ref.read(catalogViewModelProvider.notifier).refresh();
      ref.invalidate(homeProductSearchIndexProvider);
    }

    return _HomeScaffold(
      userEmail: userEmail,
      catalogState: catalogState,
      categoryOptions: categoryOptions ?? const [],
      onLogout: () => ref.read(authViewModelProvider.notifier).logout(),
      onRefresh: refreshCatalog,
      onOpenSearchPage: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const HomeSearchPage()));
      },
      onOpenCustomDelivery: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CustomDeliveryPage()),
        );
      },
    );
  }
}

class _HomeScaffold extends StatefulWidget {
  const _HomeScaffold({
    required this.userEmail,
    required this.catalogState,
    required this.categoryOptions,
    required this.onLogout,
    required this.onRefresh,
    required this.onOpenSearchPage,
    required this.onOpenCustomDelivery,
  });

  final String userEmail;
  final AsyncValue<List<Commerce>> catalogState;
  final List<CategoryOption> categoryOptions;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenSearchPage;
  final VoidCallback onOpenCustomDelivery;

  @override
  State<_HomeScaffold> createState() => _HomeScaffoldState();
}

class _HomeScaffoldState extends State<_HomeScaffold> {
  int _selectedSection = 0;
  Widget? _exploreSection;
  Widget? _ordersSection;
  Widget? _notificationsSection;

  void _selectSection(int index, {String? categoryId}) {
    if (index == _selectedSection && categoryId == null) return;
    switch (index) {
      case 1:
        if (categoryId != null) {
          _exploreSection = ExplorePage(
            key: ValueKey('explore_category_$categoryId'),
            initialCategoryId: categoryId,
          );
        } else {
          _exploreSection ??= const ExplorePage();
        }
        break;
      case 2:
        _ordersSection ??= const OrderHistoryPage();
        break;
      case 3:
        _notificationsSection ??= const NotificationsPage();
        break;
    }
    setState(() {
      _selectedSection = index;
    });
  }

  Widget _buildHomeBody(BuildContext context) {
    return AppGradientSurface(
      useSafeArea: false,
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: KeyedSubtree(
          key: const ValueKey('home_commerce_list'),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _HomeAppBar(
                userEmail: widget.userEmail,
                onLogout: widget.onLogout,
                onOpenOrderHistory: () => _selectSection(2),
                onOpenSearchPage: widget.onOpenSearchPage,
              ),
              SliverToBoxAdapter(
                child: _HomeDiscoveryContent(
                  categoryOptions: widget.categoryOptions,
                  onOpenSearchPage: widget.onOpenSearchPage,
                  onOpenExplore: () => _selectSection(1),
                  onCategorySelected: (category) =>
                      _selectSection(1, categoryId: category.functionalId),
                  onOpenCustomDelivery: widget.onOpenCustomDelivery,
                ),
              ),
              _CatalogBody(catalogState: widget.catalogState),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedSection,
        children: [
          _buildHomeBody(context),
          _exploreSection ?? const SizedBox.shrink(),
          _ordersSection ?? const SizedBox.shrink(),
          _notificationsSection ?? const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).height >= 700
          ? NavigationBar(
              selectedIndex: _selectedSection,
              onDestinationSelected: _selectSection,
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
                  icon: Icon(Icons.notifications_none_rounded),
                  selectedIcon: Icon(Icons.notifications_rounded),
                  label: 'Notificaciones',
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
      expandedHeight: 144,
      // The greeting lives in flexible space and progressively collapses above
      // the persistent search bar.
      title: MediaQuery.sizeOf(context).height < 700
          ? const Text('Inicio')
          : const SizedBox.shrink(),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.only(top: kToolbarHeight),
            child: _WelcomeIntro(email: userEmail),
          ),
        ),
      ),
      actions: [
        IconButton(
          key: const ValueKey('open_home_search_action_button'),
          tooltip: 'Buscar',
          onPressed: onOpenSearchPage,
          icon: const Icon(Icons.search_outlined),
        ),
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
    required this.categoryOptions,
    required this.onOpenSearchPage,
    required this.onOpenExplore,
    required this.onCategorySelected,
    required this.onOpenCustomDelivery,
  });

  final List<CategoryOption> categoryOptions;
  final VoidCallback onOpenSearchPage;
  final VoidCallback onOpenExplore;
  final ValueChanged<CategoryOption> onCategorySelected;
  final VoidCallback onOpenCustomDelivery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = categoryOptions;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HomeSearchQuickButton(onTap: onOpenSearchPage),
          const SizedBox(height: AppSpacing.md),
          _HomeCustomDeliveryCard(
            key: const ValueKey('open_custom_delivery_button'),
            onTap: onOpenCustomDelivery,
          ),
          if (MediaQuery.sizeOf(context).height >= 700 &&
              categories.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Explora por categoría', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 86,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final category in categories)
                    _HomeCategoryShortcut(
                      categoryKey: category.functionalId,
                      icon: CategoryOptionIcon(
                        category,
                        color: theme.colorScheme.primary,
                      ),
                      label: category.label,
                      onTap: () => onCategorySelected(category),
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
                  value: 'explore',
                ),
              ),
              variant: PromoBannerVariant.primary,
              onTap: onOpenExplore,
            ),
          ],
        ],
      ),
    );
  }
}

class _HomeSearchQuickButton extends StatelessWidget {
  const _HomeSearchQuickButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
      ),
      elevation: 1,
      child: InkWell(
        key: const ValueKey('open_home_search_page_button'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.large),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: scheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Buscar productos y servicios',
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(Icons.arrow_forward_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeCustomDeliveryCard extends StatelessWidget {
  const _HomeCustomDeliveryCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.large),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF3500A8), Color(0xFF2053C7)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                const SizedBox(
                  width: 76,
                  height: 64,
                  child: Center(
                    child: Icon(
                      Icons.door_front_door_outlined,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pedir de cualquier lugar',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Indicá origen y destino',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadii.small),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeCategoryShortcut extends StatelessWidget {
  const _HomeCategoryShortcut({
    required this.categoryKey,
    required this.icon,
    required this.label,
    this.onTap,
  });
  final String categoryKey;
  final Widget icon;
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
          key: ValueKey('home_category_$categoryKey'),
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
                  child: icon,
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

enum _CommerceSortOption {
  recommended('Recomendados'),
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
  _CommerceDeliveryFilter _selectedDeliveryFilter = _CommerceDeliveryFilter.any;
  _CommerceSortOption _selectedSortOption = _CommerceSortOption.recommended;
  bool _filtersExpanded = false;

  void _resetFilters() {
    setState(() {
      _selectedDeliveryFilter = _CommerceDeliveryFilter.any;
      _selectedSortOption = _CommerceSortOption.recommended;
    });
  }

  List<Commerce> _visibleCommerces(List<Commerce> commerces) {
    final filtered = <Commerce>[
      for (final commerce in commerces)
        if (_matchesCommerceFilters(
          commerce,
          deliveryFilter: _selectedDeliveryFilter,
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
    final visibleCommerces = _visibleCommerces(widget.commerces);
    final hasActiveFilters =
        _selectedDeliveryFilter != _CommerceDeliveryFilter.any ||
        _selectedSortOption != _CommerceSortOption.recommended;

    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _CommerceFiltersPanel(
              selectedDeliveryFilter: _selectedDeliveryFilter,
              selectedSortOption: _selectedSortOption,
              isExpanded: _filtersExpanded,
              hasActiveFilters: hasActiveFilters,
              onDeliveryFilterSelected: (nextFilter) {
                setState(() {
                  _selectedDeliveryFilter = nextFilter;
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
            // Leave enough trailing room for the last card to clear the root
            // navigation bar when it is brought into view by accessibility
            // actions or automated scrolling.
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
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
    required this.selectedDeliveryFilter,
    required this.selectedSortOption,
    required this.isExpanded,
    required this.hasActiveFilters,
    required this.onDeliveryFilterSelected,
    required this.onSortOptionSelected,
    required this.onToggleExpanded,
    required this.onClearFilters,
  });

  final _CommerceDeliveryFilter selectedDeliveryFilter;
  final _CommerceSortOption selectedSortOption;
  final bool isExpanded;
  final bool hasActiveFilters;
  final ValueChanged<_CommerceDeliveryFilter> onDeliveryFilterSelected;
  final ValueChanged<_CommerceSortOption> onSortOptionSelected;
  final VoidCallback onToggleExpanded;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeLabels = <String>[];
    if (selectedDeliveryFilter != _CommerceDeliveryFilter.any) {
      activeLabels.add(selectedDeliveryFilter.label);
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
                        'Ordenar comercios',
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
  required _CommerceDeliveryFilter deliveryFilter,
}) {
  return deliveryFilter.matches(commerce);
}

class _CommerceListItem extends StatelessWidget {
  const _CommerceListItem({required this.commerce});

  final Commerce commerce;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = commerce.categoryMetadata;
    final primaryCategory = categories.isEmpty ? '' : categories.first.name;
    final categoryLabel = categoryPresentationLabel(primaryCategory);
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
