import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/platform.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../domain/entities/commerce.dart';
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

    if (isApplePlatform) {
      return _buildCupertino(context, ref, catalogState, userEmail: userEmail);
    }

    return _buildMaterial(context, ref, catalogState, userEmail: userEmail);
  }

  Widget _buildMaterial(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Commerce>> catalogState, {
    required String userEmail,
  }) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comercios'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => ref.read(authViewModelProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (userEmail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    const Icon(Icons.person_outline),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        userEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    ref.read(catalogViewModelProvider.notifier).refresh(),
                child: _buildMaterialCatalogBody(context, catalogState),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMaterialCatalogBody(
    BuildContext context,
    AsyncValue<List<Commerce>> catalogState,
  ) {
    return catalogState.when(
      loading: () => _buildLoadingList(),
      error: (_, _) =>
          _buildMessageList(context, 'Ocurrió un error al cargar comercios.'),
      data: (commerces) {
        if (commerces.isEmpty) {
          return _buildMessageList(context, 'No hay comercios disponibles.');
        }
        return _buildCommerceList(context, commerces);
      },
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

  Widget _buildCommerceList(BuildContext context, List<Commerce> commerces) {
    return ListView.separated(
      key: const ValueKey('home_commerce_list'),
      padding: const EdgeInsets.all(16),
      itemCount: commerces.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final commerce = commerces[index];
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
      },
    );
  }

  Widget _buildCupertino(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Commerce>> catalogState, {
    required String userEmail,
  }) {
    final secondaryLabel = CupertinoColors.secondaryLabel.resolveFrom(context);
    final destructive = CupertinoColors.systemRed.resolveFrom(context);

    final slivers = <Widget>[
      CupertinoSliverNavigationBar(
        largeTitle: const Text('Comercios'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => ref.read(authViewModelProvider.notifier).logout(),
          child: Text('Salir', style: TextStyle(color: destructive)),
        ),
      ),
      CupertinoSliverRefreshControl(
        onRefresh: () => ref.read(catalogViewModelProvider.notifier).refresh(),
      ),
      if (userEmail.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Row(
              children: [
                Icon(CupertinoIcons.person, color: secondaryLabel),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    userEmail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: secondaryLabel),
                  ),
                ),
              ],
            ),
          ),
        ),
    ];

    catalogState.when(
      loading: () {
        slivers.add(
          const SliverFillRemaining(
            child: Center(child: CupertinoActivityIndicator()),
          ),
        );
      },
      error: (_, _) {
        slivers.add(
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text('Ocurrió un error al cargar comercios.')),
          ),
        );
      },
      data: (commerces) {
        if (commerces.isEmpty) {
          slivers.add(
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('No hay comercios disponibles.')),
            ),
          );
        } else {
          slivers.add(
            SliverToBoxAdapter(
              child: CupertinoListSection.insetGrouped(
                key: const ValueKey('home_commerce_list'),
                hasLeading: false,
                children: [
                  for (final commerce in commerces)
                    CupertinoListTile(
                      key: ValueKey('commerce_${commerce.id}'),
                      title: Text(commerce.name),
                      subtitle: Text(
                        '${commerce.category} • ${commerce.rating.toStringAsFixed(1)}',
                      ),
                      additionalInfo: Text('${commerce.deliveryMinutes} min'),
                      trailing: const CupertinoListTileChevron(),
                      onTap: () {
                        Navigator.of(context).push(
                          CupertinoPageRoute<void>(
                            builder: (_) => CommercePage(commerce: commerce),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          );
        }
      },
    );

    return CupertinoPageScaffold(
      child: SafeArea(
        top: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: slivers,
        ),
      ),
    );
  }
}
