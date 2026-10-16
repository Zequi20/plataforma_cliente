import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../domain/entities/app_role.dart';
import '../viewmodels/auth_viewmodel.dart';

/// Shown if a merchant or courier session ever reaches the customer app.
///
/// Login already rejects those accounts with the same guidance; this screen
/// only replaces the empty role panels the app used to show.
class OtherRoleNoticePage extends ConsumerWidget {
  const OtherRoleNoticePage({super.key, required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final message = switch (role) {
      AppRole.courier =>
        'Tu cuenta es de repartidor. Usa la app de repartidores para recibir '
            'y entregar pedidos.',
      AppRole.merchant =>
        'Tu cuenta es de comercio. Usa la app de comercios para gestionar tus '
            'pedidos.',
      AppRole.customer => 'Tu cuenta no está habilitada para realizar compras.',
    };

    return Scaffold(
      body: AppGradientSurface(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.formMaxWidth),
            child: Padding(
              padding: AppInsets.screen,
              child: Card(
                child: Padding(
                  padding: AppInsets.card,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.switch_account_outlined,
                        size: 40,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Esta app es para clientes',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(message, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: AppSpacing.xl),
                      FilledButton(
                        key: const ValueKey('other_role_logout_button'),
                        onPressed: () =>
                            ref.read(authViewModelProvider.notifier).logout(),
                        child: const Text('Cerrar sesión'),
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
