import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../orders/presentation/pages/order_history_page.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../viewmodels/catalog_viewmodel.dart';
import '../viewmodels/home_product_search_viewmodel.dart';
import 'commerce_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late final TextEditingController _searchController;
  final LayerLink _searchFieldLayerLink = LayerLink();
  String _searchQuery = '';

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

  Future<void> _refreshCatalog() async {
    await ref.read(catalogViewModelProvider.notifier).refresh();
    ref.invalidate(homeProductSearchIndexProvider);
    if (_searchQuery.trim().isNotEmpty) {
      await ref.read(homeProductSearchIndexProvider.future);
    }
  }

  void _clearSearch() {
    _searchController.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = ref.watch(
      authViewModelProvider.select((state) => state.user?.email ?? ''),
    );
    final catalogState = ref.watch(catalogViewModelProvider);
    final searchResultsState = ref.watch(
      homeProductSearchProvider(_searchQuery),
    );

    return _HomeScaffold(
      userEmail: userEmail,
      catalogState: catalogState,
      searchQuery: _searchQuery,
      searchController: _searchController,
      searchResultsState: searchResultsState,
      searchFieldLayerLink: _searchFieldLayerLink,
      onLogout: () => ref.read(authViewModelProvider.notifier).logout(),
      onRefresh: _refreshCatalog,
      onClearSearch: _clearSearch,
      onOpenOrderHistory: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const OrderHistoryPage()),
        );
      },
    );
  }
}

class _HomeScaffold extends StatelessWidget {
  const _HomeScaffold({
    required this.userEmail,
    required this.catalogState,
    required this.searchQuery,
    required this.searchController,
    required this.searchResultsState,
    required this.searchFieldLayerLink,
    required this.onLogout,
    required this.onRefresh,
    required this.onClearSearch,
    required this.onOpenOrderHistory,
  });

  final String userEmail;
  final AsyncValue<List<Commerce>> catalogState;
  final String searchQuery;
  final TextEditingController searchController;
  final AsyncValue<List<HomeProductSearchResult>> searchResultsState;
  final LayerLink searchFieldLayerLink;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final VoidCallback onClearSearch;
  final VoidCallback onOpenOrderHistory;

  @override
  Widget build(BuildContext context) {
    final isSearchActive = searchQuery.trim().isNotEmpty;
    final overlayWidth = MediaQuery.sizeOf(context).width - 40;

    return Scaffold(
      appBar: _HomeAppBar(
        onLogout: onLogout,
        onOpenOrderHistory: onOpenOrderHistory,
      ),
      body: AppGradientSurface(
        child: Stack(
          children: [
            Column(
              children: [
                _WelcomeBlock(
                  email: userEmail,
                  searchController: searchController,
                  searchFieldLayerLink: searchFieldLayerLink,
                  isSearchActive: isSearchActive,
                  onClearSearch: onClearSearch,
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: onRefresh,
                    child: _CatalogBody(catalogState: catalogState),
                  ),
                ),
              ],
            ),
            if (isSearchActive)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: false,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: CompositedTransformFollower(
                      link: searchFieldLayerLink,
                      showWhenUnlinked: false,
                      targetAnchor: Alignment.bottomLeft,
                      followerAnchor: Alignment.topLeft,
                      offset: const Offset(0, 8),
                      child: Material(
                        color: Colors.transparent,
                        child: SizedBox(
                          width: overlayWidth,
                          child: _SearchSuggestionsList(
                            searchQuery: searchQuery,
                            searchResultsState: searchResultsState,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _HomeAppBar({required this.onLogout, required this.onOpenOrderHistory});

  final VoidCallback onLogout;
  final VoidCallback onOpenOrderHistory;

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: const Text('Inicio'),
      actions: [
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

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class _WelcomeBlock extends StatelessWidget {
  const _WelcomeBlock({
    required this.email,
    required this.searchController,
    required this.searchFieldLayerLink,
    required this.isSearchActive,
    required this.onClearSearch,
  });

  final String email;
  final TextEditingController searchController;
  final LayerLink searchFieldLayerLink;
  final bool isSearchActive;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstName = _firstNameFromEmail(email);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (email.isNotEmpty)
            Text(
              'Hola ${firstName.isEmpty ? 'de nuevo' : firstName}',
              style: theme.textTheme.headlineMedium,
            ),
          if (email.isNotEmpty) const SizedBox(height: AppSpacing.sm),
          Text(
            '¿Qué vas a pedir hoy?',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          CompositedTransformTarget(
            link: searchFieldLayerLink,
            child: Material(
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
                    const SizedBox(width: 6),
                    Icon(
                      Icons.search_outlined,
                      color: scheme.onSurfaceVariant,
                      size: 20,
                    ),
                    Expanded(
                      child: TextField(
                        controller: searchController,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Buscar productos y servicios',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                    if (isSearchActive)
                      IconButton(
                        tooltip: 'Limpiar búsqueda',
                        onPressed: onClearSearch,
                        icon: const Icon(Icons.close_rounded),
                        visualDensity: VisualDensity.compact,
                      ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Material(
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.medium),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Elegí tus productos favoritos y pedí en minutos',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Descubrí todo lo que te gusta, armá tu carrito y disfrutá tu pedido donde estés.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.local_shipping_outlined,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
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

class _SearchSuggestionsList extends StatelessWidget {
  const _SearchSuggestionsList({
    required this.searchQuery,
    required this.searchResultsState,
  });

  final String searchQuery;
  final AsyncValue<List<HomeProductSearchResult>> searchResultsState;

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = searchQuery.trim();
    if (trimmedQuery.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadii.medium),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: searchResultsState.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Text(
            _resolveCatalogErrorMessage(
              error,
              fallbackMessage: 'No se pudo buscar en el catálogo.',
            ),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        data: (results) {
          if (results.isEmpty) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Text(
                'No encontramos productos o servicios para "$trimmedQuery".',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            );
          }

          final visibleResults = results.take(6).toList(growable: false);
          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: ListView.separated(
              key: const ValueKey('home_search_suggestions_list'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              itemCount: visibleResults.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, indent: 14, endIndent: 14),
              itemBuilder: (context, index) {
                return _SearchSuggestionItem(result: visibleResults[index]);
              },
            ),
          );
        },
      ),
    );
  }
}

class _SearchSuggestionItem extends StatelessWidget {
  const _SearchSuggestionItem({required this.result});

  final HomeProductSearchResult result;

  @override
  Widget build(BuildContext context) {
    final product = result.product;
    final commerce = result.commerce;
    final description = product.description.trim();
    final theme = Theme.of(context);

    return InkWell(
      key: ValueKey('search_suggestion_${commerce.id}_${product.id}'),
      onTap: () {
        FocusScope.of(context).unfocus();
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CommercePage(commerce: commerce),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            _ProductSearchAvatar(
              imageUrl: product.imageUrl,
              type: product.type,
            ),
            const SizedBox(width: 10),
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
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    commerce.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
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
            const SizedBox(width: 8),
            const Icon(Icons.arrow_outward_rounded, size: 18),
          ],
        ),
      ),
    );
  }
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
    return const AppScrollableState(child: CircularProgressIndicator());
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return AppScrollableState(
      horizontalPadding: AppInsets.messageHorizontal,
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    );
  }
}

class _CommerceList extends StatelessWidget {
  const _CommerceList({required this.commerces});

  final List<Commerce> commerces;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('home_commerce_list'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      itemCount: commerces.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
      itemBuilder: (context, index) {
        final commerce = commerces[index];
        return _CommerceListItem(commerce: commerce);
      },
    );
  }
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

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: InkWell(
        key: ValueKey('commerce_${commerce.id}'),
        borderRadius: BorderRadius.circular(AppRadii.medium),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommercePage(commerce: commerce),
            ),
          );
        },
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
                    Text(commerce.name, style: theme.textTheme.titleMedium),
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
                Icons.chevron_right_rounded,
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
