import 'package:flutter/material.dart';

import '../../auth/session_controller.dart';
import '../models/commerce.dart';
import '../repository/catalog_repository.dart';
import 'commerce_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.sessionController,
    required this.catalogRepository,
  });

  final SessionController sessionController;
  final CatalogRepository catalogRepository;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Commerce>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.catalogRepository.listCommerces();
  }

  Future<void> _refresh() async {
    setState(() {
      _future = widget.catalogRepository.listCommerces();
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = widget.sessionController.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comercios'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: widget.sessionController.logout,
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
                onRefresh: _refresh,
                child: FutureBuilder<List<Commerce>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return ListView(
                        children: [
                          const SizedBox(height: 96),
                          Center(
                            child: Text(
                              'Ocurrió un error al cargar comercios.',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                        ],
                      );
                    }
                    final commerces = snapshot.data ?? const <Commerce>[];
                    if (commerces.isEmpty) {
                      return ListView(
                        children: [
                          const SizedBox(height: 96),
                          Center(
                            child: Text(
                              'No hay comercios disponibles.',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ),
                        ],
                      );
                    }
                    return ListView.separated(
                      key: const ValueKey('home_commerce_list'),
                      padding: const EdgeInsets.all(16),
                      itemCount: commerces.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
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
                                  builder: (_) => CommerceScreen(
                                    commerce: commerce,
                                    catalogRepository: widget.catalogRepository,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
