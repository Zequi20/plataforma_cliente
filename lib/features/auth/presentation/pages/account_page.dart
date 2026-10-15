import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../domain/entities/app_user.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../widgets/privacy_policy_link.dart';
import 'delete_account_page.dart';
import 'profile_form_page.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authViewModelProvider.select((state) => state.user));

    return Scaffold(
      appBar: AppBar(title: const Text('Cuenta')),
      body: AppGradientSurface(
        child: ListView(
          key: const ValueKey('account_page'),
          padding: AppInsets.listPage,
          children: [
            if (user != null) ...[
              _AccountHeader(user: user),
              const SizedBox(height: AppSpacing.lg),
              _ProfileCard(
                user: user,
                onEdit: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProfileFormPage.edit(),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  if (isPrivacyPolicyConfigured) ...[
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Política de privacidad'),
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => openPrivacyPolicy(context),
                    ),
                    const Divider(),
                  ],
                  ListTile(
                    key: const ValueKey('account_logout_tile'),
                    leading: const Icon(Icons.logout_outlined),
                    title: const Text('Cerrar sesión'),
                    onTap: () => _confirmLogout(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            TextButton.icon(
              key: const ValueKey('account_delete_button'),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DeleteAccountPage(),
                ),
              ),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Eliminar mi cuenta'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: const Text(
          'Para volver a pedir tendrás que iniciar sesión de nuevo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const ValueKey('confirm_logout_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authViewModelProvider.notifier).logout();
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = user.nickname?.trim();
    final initial = (name != null && name.isNotEmpty ? name : user.email)
        .characters
        .first
        .toUpperCase();

    return Row(
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          child: Text(initial, style: theme.textTheme.titleLarge),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (name != null && name.isNotEmpty)
                Text(name, style: theme.textTheme.titleLarge),
              Text(
                user.email,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user, required this.onEdit});

  final AppUser user;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            key: const ValueKey('account_name_tile'),
            leading: const Icon(Icons.person_outline_rounded),
            title: const Text('Nombre'),
            subtitle: Text(_valueOrPlaceholder(user.nickname)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onEdit,
          ),
          const Divider(),
          ListTile(
            key: const ValueKey('account_phone_tile'),
            leading: const Icon(Icons.phone_outlined),
            title: const Text('Teléfono'),
            subtitle: Text(_valueOrPlaceholder(user.phone)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onEdit,
          ),
        ],
      ),
    );
  }

  String _valueOrPlaceholder(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? 'Agregar' : text;
  }
}
