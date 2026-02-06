import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/platform.dart';
import '../../domain/entities/commerce.dart';
import '../../domain/entities/product.dart';
import '../viewmodels/commerce_products_viewmodel.dart';

class CommercePage extends ConsumerWidget {
  const CommercePage({super.key, required this.commerce});

  final Commerce commerce;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsState = ref.watch(
      commerceProductsViewModelProvider(commerce.id),
    );

    if (isApplePlatform) {
      return _buildCupertino(context, ref, productsState, commerce: commerce);
    }

    return _buildMaterial(context, ref, productsState, commerce: commerce);
  }

  Widget _buildMaterial(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Product>> productsState, {
    required Commerce commerce,
  }) {
    return Scaffold(
      appBar: AppBar(title: Text(commerce.name)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref
              .read(commerceProductsViewModelProvider(commerce.id).notifier)
              .refresh(),
          child: _buildMaterialBody(context, productsState, commerce: commerce),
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
      error: (_, _) =>
          _buildMessageList(context, 'Ocurrió un error al cargar productos.'),
      data: (products) =>
          _buildProductList(context, commerce: commerce, products: products),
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

  Widget _buildProductList(
    BuildContext context, {
    required Commerce commerce,
    required List<Product> products,
  }) {
    return ListView.separated(
      key: const ValueKey('commerce_product_list'),
      padding: const EdgeInsets.all(16),
      itemCount: products.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    commerce.category,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Entrega: ~${commerce.deliveryMinutes} min • Rating: ${commerce.rating.toStringAsFixed(1)}',
                  ),
                ],
              ),
            ),
          );
        }

        final product = products[index - 1];
        return Card(
          child: ListTile(
            title: Text(product.name),
            subtitle: Text(product.description),
            trailing: Text(
              'S/ ${product.price.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCupertino(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Product>> productsState, {
    required Commerce commerce,
  }) {
    final slivers = <Widget>[
      CupertinoSliverNavigationBar(
        largeTitle: Text(commerce.name),
        previousPageTitle: 'Comercios',
      ),
      CupertinoSliverRefreshControl(
        onRefresh: () => ref
            .read(commerceProductsViewModelProvider(commerce.id).notifier)
            .refresh(),
      ),
    ];

    productsState.when(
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
            child: Center(child: Text('Ocurrió un error al cargar productos.')),
          ),
        );
      },
      data: (products) {
        slivers.addAll([
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              hasLeading: false,
              header: const Text('Información'),
              children: [
                CupertinoListTile(
                  title: const Text('Categoría'),
                  additionalInfo: Text(commerce.category),
                ),
                CupertinoListTile(
                  title: const Text('Entrega'),
                  additionalInfo: Text('~${commerce.deliveryMinutes} min'),
                ),
                CupertinoListTile(
                  title: const Text('Rating'),
                  additionalInfo: Text(commerce.rating.toStringAsFixed(1)),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: CupertinoListSection.insetGrouped(
              key: const ValueKey('commerce_product_list'),
              hasLeading: false,
              header: const Text('Productos'),
              children: [
                for (final product in products)
                  CupertinoListTile(
                    title: Text(product.name),
                    subtitle: Text(product.description),
                    additionalInfo: Text(
                      'S/ ${product.price.toStringAsFixed(2)}',
                    ),
                  ),
              ],
            ),
          ),
        ]);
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
