import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../orders/presentation/pages/order_history_page.dart';
import '../../domain/entities/commerce.dart';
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
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final VoidCallback onClearSearch;
  final VoidCallback onOpenOrderHistory;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _HomeAppBar(
        onLogout: onLogout,
        onOpenOrderHistory: onOpenOrderHistory,
      ),
      body: AppGradientSurface(
        child: Column(
          children: [
            _WelcomeBlock(
              email: userEmail,
              searchController: searchController,
              isSearchActive: searchQuery.trim().isNotEmpty,
              onClearSearch: onClearSearch,
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: onRefresh,
                child: _CatalogBody(
                  catalogState: catalogState,
                  searchQuery: searchQuery,
                  searchResultsState: searchResultsState,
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
        IconButton(onPressed: null, icon: Icon(Icons.notifications)),
        IconButton(
          key: const ValueKey('open_order_history_button'),
          tooltip: 'Pedidos',
          onPressed: onOpenOrderHistory,
          icon: const Icon(Icons.shopping_cart),
        ),
        IconButton(
          tooltip: 'Cerrar sesión',
          onPressed: onLogout,
          icon: const Icon(Icons.logout),
        ),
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
    required this.isSearchActive,
    required this.onClearSearch,
  });

  final String email;
  final TextEditingController searchController;
  final bool isSearchActive;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final firstName = _firstNameFromEmail(email);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (email.isNotEmpty)
            Text(
              'Hola ${firstName.isEmpty ? 'de nuevo' : firstName}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          if (email.isNotEmpty) const SizedBox(height: 4),
          Text(
            '¿Qué vas a pedir hoy?',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE4E9F2)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                const SizedBox(width: 6),
                Icon(Icons.search, color: scheme.secondary, size: 20),
                Expanded(
                  child: TextField(
                    controller: searchController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Buscar productos de cualquier comercio',
                      hintStyle: Theme.of(context).textTheme.bodyMedium,
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF212834),
                    ),
                  ),
                ),
                if (isSearchActive)
                  IconButton(
                    tooltip: 'Limpiar búsqueda',
                    onPressed: onClearSearch,
                    icon: const Icon(Icons.close_rounded),
                    visualDensity: VisualDensity.compact,
                  )
                else
                  AppPill(
                    color: const Color(0xFFFFEAE8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: const Text(
                      'HOT',
                      style: TextStyle(
                        color: Color(0xFFFF3B30),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFFFF655B), Color(0xFFFF3B30)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33FF3B30),
                  blurRadius: 20,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Envío gratis en tu primer pedido',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Válido en comercios seleccionados hoy.',
                          style: TextStyle(
                            color: Color(0xE6FFFFFF),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0x2EFFFFFF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.local_shipping_outlined,
                      color: Colors.white,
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
  const _CatalogBody({
    required this.catalogState,
    required this.searchQuery,
    required this.searchResultsState,
  });

  final AsyncValue<List<Commerce>> catalogState;
  final String searchQuery;
  final AsyncValue<List<HomeProductSearchResult>> searchResultsState;

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = searchQuery.trim();
    if (trimmedQuery.isNotEmpty) {
      return searchResultsState.when(
        loading: () => const _LoadingList(),
        error: (error, _) => _MessageList(
          message: _resolveCatalogErrorMessage(
            error,
            fallbackMessage: 'Ocurrió un error al buscar productos.',
          ),
        ),
        data: (results) {
          if (results.isEmpty) {
            return _MessageList(
              message: 'No encontramos productos para "$trimmedQuery".',
            );
          }
          return _GlobalProductResultsList(results: results);
        },
      );
    }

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

class _GlobalProductResultsList extends StatelessWidget {
  const _GlobalProductResultsList({required this.results});

  final List<HomeProductSearchResult> results;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('home_search_product_list'),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return _GlobalProductResultItem(result: results[index]);
      },
    );
  }
}

class _GlobalProductResultItem extends StatelessWidget {
  const _GlobalProductResultItem({required this.result});

  final HomeProductSearchResult result;

  @override
  Widget build(BuildContext context) {
    final product = result.product;
    final commerce = result.commerce;
    final theme = Theme.of(context);
    final description = product.description.trim();

    return Card(
      child: InkWell(
        key: ValueKey('search_product_${commerce.id}_${product.id}'),
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommercePage(commerce: commerce),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _ProductSearchAvatar(imageUrl: product.imageUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      commerce.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF3C5DD8),
                      ),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppPill(
                    padding: AppInsets.pillCompact,
                    child: Text(
                      CurrencyFormatter.formatGuarani(product.price),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ],
          ),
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
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      itemCount: commerces.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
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

    return Card(
      child: InkWell(
        key: ValueKey('commerce_${commerce.id}'),
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommercePage(commerce: commerce),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _CommerceAvatar(imageUrl: commerce.imageUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(commerce.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(commerce.category, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        AppIconLabelPill(
                          icon: Icons.schedule_rounded,
                          label: '${commerce.deliveryMinutes} min',
                          padding: AppInsets.pillCompact,
                          gap: AppSpacing.xs,
                        ),
                        const SizedBox(width: 6),
                        AppIconLabelPill(
                          icon: Icons.star_rounded,
                          label: commerce.rating.toStringAsFixed(1),
                          padding: AppInsets.pillCompact,
                          gap: AppSpacing.xs,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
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
  const _ProductSearchAvatar({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return const _ProductSearchAvatarFallback();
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
          errorBuilder: (_, _, _) => const _ProductSearchAvatarFallback(),
        ),
      ),
    );
  }
}

class _ProductSearchAvatarFallback extends StatelessWidget {
  const _ProductSearchAvatarFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFFEFF3FF), Color(0xFFDDE6FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Icon(
        Icons.fastfood_rounded,
        color: Color(0xFF3C5DD8),
        size: 28,
      ),
    );
  }
}

class _CommerceAvatarFallback extends StatelessWidget {
  const _CommerceAvatarFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFFFFF0EE), Color(0xFFFFDCD8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Icon(
        Icons.storefront_rounded,
        color: Color(0xFFFF3B30),
        size: 28,
      ),
    );
  }
}
