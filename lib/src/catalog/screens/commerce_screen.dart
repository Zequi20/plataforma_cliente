import 'package:flutter/material.dart';

import '../models/commerce.dart';
import '../models/product.dart';
import '../repository/catalog_repository.dart';

class CommerceScreen extends StatefulWidget {
  const CommerceScreen({
    super.key,
    required this.commerce,
    required this.catalogRepository,
  });

  final Commerce commerce;
  final CatalogRepository catalogRepository;

  @override
  State<CommerceScreen> createState() => _CommerceScreenState();
}

class _CommerceScreenState extends State<CommerceScreen> {
  late Future<List<Product>> _future;

  @override
  void initState() {
    super.initState();
    _future =
        widget.catalogRepository.listProducts(commerceId: widget.commerce.id);
  }

  @override
  Widget build(BuildContext context) {
    final commerce = widget.commerce;
    return Scaffold(
      appBar: AppBar(title: Text(commerce.name)),
      body: SafeArea(
        child: FutureBuilder<List<Product>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Ocurrió un error al cargar productos.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              );
            }

            final products = snapshot.data ?? const <Product>[];
            return ListView.separated(
              key: const ValueKey('commerce_product_list'),
              padding: const EdgeInsets.all(16),
              itemCount: products.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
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
          },
        ),
      ),
    );
  }
}
