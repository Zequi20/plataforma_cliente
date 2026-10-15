import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../widgets/auth_message_banner.dart';

/// Confirmation step required by Google Play before deleting the account.
class DeleteAccountPage extends ConsumerStatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  ConsumerState<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends ConsumerState<DeleteAccountPage> {
  bool _isDeleting = false;
  String? _errorMessage;

  Future<void> _deleteAccount() async {
    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authViewModelProvider.notifier).deleteAccount();
    } on AuthActionException catch (error) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _errorMessage = error.message;
      });
      return;
    }
    if (!mounted) return;
    // AuthGate already shows Login with the confirmation message.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final errorMessage = _errorMessage;

    return Scaffold(
      appBar: AppBar(title: const Text('Eliminar cuenta')),
      body: AppGradientSurface(
        child: ListView(
          padding: AppInsets.listPage,
          children: [
            Card(
              child: Padding(
                padding: AppInsets.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 40,
                      color: scheme.error,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Eliminar tu cuenta es permanente',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const _ConsequenceLine(
                      icon: Icons.person_off_outlined,
                      text:
                          'Borramos tu nombre, tu correo y tu teléfono. No se '
                          'puede deshacer.',
                    ),
                    const _ConsequenceLine(
                      icon: Icons.receipt_long_outlined,
                      text: 'Tu historial de pedidos deja de estar disponible.',
                    ),
                    const _ConsequenceLine(
                      icon: Icons.delivery_dining_outlined,
                      text:
                          'Si tienes un pedido en curso, espera a que termine '
                          'antes de eliminar la cuenta.',
                    ),
                    const _ConsequenceLine(
                      icon: Icons.person_add_alt_outlined,
                      text:
                          'Si vuelves a entrar con el mismo correo o con '
                          'Google, se creará una cuenta nueva y vacía.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (errorMessage != null) ...[
              AuthMessageBanner(
                key: const ValueKey('delete_account_error'),
                message: errorMessage,
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            FilledButton(
              key: const ValueKey('confirm_delete_account_button'),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
                minimumSize: const Size.fromHeight(AppControlHeights.standard),
              ),
              onPressed: _isDeleting ? null : _deleteAccount,
              child: _isDeleting
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onError,
                      ),
                    )
                  : const Text('Eliminar definitivamente'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
              child: const Text('Volver'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConsequenceLine extends StatelessWidget {
  const _ConsequenceLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
