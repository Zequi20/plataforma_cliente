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
      onOpenSearchPage: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const HomeSearchPage()));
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
  });

  final String userEmail;
  final AsyncValue<List<Commerce>> catalogState;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenOrderHistory;
  final VoidCallback onOpenSearchPage;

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
            _WelcomeBlock(email: userEmail, onOpenSearchPage: onOpenSearchPage),
            Expanded(
              child: RefreshIndicator(
                onRefresh: onRefresh,
                child: _CatalogBody(catalogState: catalogState),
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
  const _WelcomeBlock({required this.email, required this.onOpenSearchPage});

  final String email;
  final VoidCallback onOpenSearchPage;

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
          Material(
            color: scheme.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.medium),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            child: InkWell(
              key: const ValueKey('open_home_search_page_button'),
              borderRadius: BorderRadius.circular(AppRadii.medium),
              onTap: onOpenSearchPage,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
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
