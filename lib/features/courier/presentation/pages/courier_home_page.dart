import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';

class CourierHomePage extends ConsumerWidget {
  const CourierHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authViewModelProvider.select((state) => state.user));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Portal repartidor'),
        actions: [
          const NotificationBellButton(),
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => ref.read(authViewModelProvider.notifier).logout(),
            icon: const Icon(Icons.logout_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Panel del repartidor',
                        key: const ValueKey('courier_home_title'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'La sesión quedó asociada al rol de repartidor. Este portal ya quedó separado del flujo de cliente para conectar asignaciones, ruta y estados de entrega.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Email: ${user?.email ?? '-'}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Courier ID: ${user?.courierId ?? 'pendiente de exponer en backend'}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
