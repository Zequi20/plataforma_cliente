import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../viewmodels/auth_viewmodel.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isShowingErrorDialog = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AuthState>(
      authViewModelProvider,
      _onAuthStateChanged,
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Ingresa tu correo electrónico.';
    if (!v.contains('@')) return 'Correo electrónico inválido.';
    return null;
  }

  String? _validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Ingresa tu contraseña.';
    if (v.length < 8) return 'Mínimo 8 caracteres.';
    return null;
  }

  Future<void> _submit() async {
    final formState = _formKey.currentState;
    if (formState == null) return;
    if (!formState.validate()) return;

    await ref
        .read(authViewModelProvider.notifier)
        .login(
          email: _emailController.text,
          password: _passwordController.text,
        );
  }

  void _onAuthStateChanged(AuthState? previous, AuthState next) {
    final nextError = next.errorMessage;
    if (nextError == null) return;
    if (nextError == previous?.errorMessage) return;
    if (_isShowingErrorDialog) return;

    _isShowingErrorDialog = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        await showGenericErrorDialog(
          context,
          title: 'Error',
          details: nextError,
        );
      } finally {
        _isShowingErrorDialog = false;
      }

      if (!mounted) return;
      ref.read(authViewModelProvider.notifier).clearError();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authViewModelProvider);
    final isSubmitting = authState.isSubmitting;

    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar sesión')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxHeight < 640;
            return SingleChildScrollView(
              padding: appKeyboardAwareScrollPadding(context, AppInsets.screen),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppLayout.formMaxWidth,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isCompact)
                        const _CompactHero()
                      else
                        const _HeroBanner(),
                      const SizedBox(height: AppSpacing.lg),
                      Card(
                        child: Padding(
                          padding: AppInsets.card,
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Bienvenido a Múltiple El Ponce',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineSmall,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'Entregas rápidas, seguimiento en vivo y compras sencillas.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: AppSpacing.xl),
                                AppFocusScrollField(
                                  child: TextFormField(
                                    key: const ValueKey('login_email'),
                                    controller: _emailController,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    decoration: const InputDecoration(
                                      labelText: 'Correo electrónico',
                                      hintText: 'tu@email.com',
                                    ),
                                    validator: _validateEmail,
                                    enabled: !isSubmitting,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                AppFocusScrollField(
                                  child: TextFormField(
                                    key: const ValueKey('login_password'),
                                    controller: _passwordController,
                                    obscureText: true,
                                    autofillHints: const [
                                      AutofillHints.password,
                                    ],
                                    decoration: const InputDecoration(
                                      labelText: 'Contraseña',
                                      hintText: '••••••••',
                                    ),
                                    validator: _validatePassword,
                                    enabled: !isSubmitting,
                                    onFieldSubmitted: (_) => _submit(),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                FilledButton(
                                  key: const ValueKey('login_button'),
                                  onPressed: isSubmitting ? null : _submit,
                                  child: isSubmitting
                                      ? SizedBox(
                                          height: 18,
                                          width: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  Theme.of(
                                                    context,
                                                  ).colorScheme.onPrimary,
                                                ),
                                          ),
                                        )
                                      : const Text('Entrar'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CompactHero extends StatelessWidget {
  const _CompactHero();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: AppInsets.control,
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: SizedBox(
                width: 32,
                height: 32,
                child: Icon(
                  Icons.delivery_dining_outlined,
                  color: scheme.primary,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Pide fácil, rápido y con tracking en vivo',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.medium),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: SizedBox(
                width: 42,
                height: 42,
                child: Icon(
                  Icons.delivery_dining_outlined,
                  color: scheme.primary,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Tu producto favorito en minutos',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Explora comercios, arma tu carrito y sigue tu pedido en tiempo real.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
