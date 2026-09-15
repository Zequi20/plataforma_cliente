import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../../notifications/presentation/widgets/notification_bell_button.dart';

class CourierHomePage extends ConsumerWidget {
  const CourierHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authViewModelProvider.select((state) => state.user));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel del repartidor'),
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
      body: AppGradientSurface(
        child: Padding(
          padding: AppInsets.screen,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.contentMaxWidth,
              ),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      color: Theme.of(context).colorScheme.primary,
                      child: Row(
                        children: [
                          Icon(
                            Icons.delivery_dining_rounded,
                            color: Theme.of(context).colorScheme.onPrimary,
                            size: AppIconSizes.role,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              'Panel del repartidor',
                              key: const ValueKey('courier_home_title'),
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: AppInsets.card,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Consulta desde aquí tus entregas asignadas, rutas y avances.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            'Correo electrónico: ${user?.email ?? '-'}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            user?.courierId == null
                                ? 'El perfil de repartidor todavía no está asociado a esta cuenta.'
                                : 'Perfil de repartidor asociado correctamente.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: user?.courierId == null
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant
                                      : AppColors.success,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
