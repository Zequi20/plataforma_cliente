import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../orders/presentation/pages/order_history_page.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../viewmodels/catalog_viewmodel.dart';
import 'commerce_page.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userEmail = ref.watch(
      authViewModelProvider.select((state) => state.user?.email ?? ''),
    );
    final catalogState = ref.watch(catalogViewModelProvider);

    return _HomeScaffold(
      userEmail: userEmail,
      catalogState: catalogState,
      onLogout: () => ref.read(authViewModelProvider.notifier).logout(),
      onRefresh: () => ref.read(catalogViewModelProvider.notifier).refresh(),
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
    required this.onLogout,
    required this.onRefresh,
    required this.onOpenOrderHistory,
  });

  final String userEmail;
  final AsyncValue<List<Commerce>> catalogState;
  final VoidCallback onLogout;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenOrderHistory;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _HomeAppBar(
        onLogout: onLogout,
        onOpenOrderHistory: onOpenOrderHistory,
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (userEmail.isNotEmpty) _UserHeader(email: userEmail),
            const SizedBox(height: 8),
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
          icon: const Icon(Icons.logout),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class _UserHeader extends StatelessWidget {
  const _UserHeader({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          const Icon(Icons.person_outline),
          const SizedBox(width: 8),
          Expanded(
            child: Text(email, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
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
    return ListView(
      physics: AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: 96),
        Center(child: CircularProgressIndicator()),
      ],
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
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
}

class _CommerceList extends StatelessWidget {
  const _CommerceList({required this.commerces});

  final List<Commerce> commerces;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('home_commerce_list'),
      padding: const EdgeInsets.all(16),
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
    return Card(
      child: ListTile(
        key: ValueKey('commerce_${commerce.id}'),
        leading: CircleAvatar(
          child: Icon(
            Icons.storefront,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(commerce.name),
        subtitle: Text(
          '${commerce.category} • ${commerce.deliveryMinutes} min • ${commerce.rating.toStringAsFixed(1)}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommercePage(commerce: commerce),
            ),
          );
        },
      ),
    );
  }
}
