import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../widgets/auth_message_banner.dart';
import '../widgets/google_sign_in_button.dart';
import 'password_reset_page.dart';
import 'register_page.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isEmailFormExpanded = false;
  bool _obscurePassword = true;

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

  // The 8-character rule belongs to registration. Existing accounts may have
  // shorter passwords, so login only asks for a non-empty value.
  String? _validatePassword(String? value) {
    if ((value ?? '').isEmpty) return 'Ingresa tu contraseña.';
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

  void _openRegister() {
    ref.read(authViewModelProvider.notifier).clearError();
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const RegisterPage()));
  }

  Future<void> _openPasswordReset() async {
    ref.read(authViewModelProvider.notifier).clearError();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PasswordResetPage(initialEmail: _emailController.text),
      ),
    );
    if (changed != true || !mounted) return;
    _passwordController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Contraseña actualizada. Ya puedes iniciar sesión.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authViewModelProvider);
    final isSubmitting = authState.isSubmitting;
    final isGoogleAvailable = ref.watch(googleSignInAvailableProvider);
    final showEmailForm = _isEmailFormExpanded || !isGoogleAvailable;
    final errorMessage = authState.errorMessage;
    final noticeMessage = authState.noticeMessage;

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
                                  'Bienvenido a El Ponce',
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
                                if (noticeMessage != null) ...[
                                  AuthMessageBanner(
                                    key: const ValueKey('login_notice'),
                                    message: noticeMessage,
                                    tone: AuthMessageTone.info,
                                  ),
                                  const SizedBox(height: AppSpacing.lg),
                                ],
                                if (errorMessage != null) ...[
                                  AuthMessageBanner(
                                    key: const ValueKey('login_error'),
                                    message: errorMessage,
                                  ),
                                  const SizedBox(height: AppSpacing.lg),
                                ],
                                if (isGoogleAvailable) ...[
                                  GoogleSignInButton(
                                    isLoading:
                                        authState.pendingMethod ==
                                        AuthMethod.google,
                                    onPressed: isSubmitting
                                        ? null
                                        : () => ref
                                              .read(
                                                authViewModelProvider.notifier,
                                              )
                                              .loginWithGoogle(),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                ],
                                if (showEmailForm)
                                  _EmailLoginFields(
                                    emailController: _emailController,
                                    passwordController: _passwordController,
                                    obscurePassword: _obscurePassword,
                                    isEnabled: !isSubmitting,
                                    isLoading:
                                        authState.pendingMethod ==
                                        AuthMethod.password,
                                    validateEmail: _validateEmail,
                                    validatePassword: _validatePassword,
                                    onTogglePassword: () => setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    }),
                                    onSubmit: _submit,
                                    onForgotPassword: _openPasswordReset,
                                  )
                                else
                                  OutlinedButton.icon(
                                    key: const ValueKey(
                                      'login_with_email_button',
                                    ),
                                    onPressed: isSubmitting
                                        ? null
                                        : () => setState(() {
                                            _isEmailFormExpanded = true;
                                          }),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(
                                        AppControlHeights.standard,
                                      ),
                                    ),
                                    icon: const Icon(Icons.mail_outline),
                                    label: const Text('Entrar con email'),
                                  ),
                                const SizedBox(height: AppSpacing.sm),
                                TextButton(
                                  key: const ValueKey('open_register_button'),
                                  onPressed: isSubmitting
                                      ? null
                                      : _openRegister,
                                  child: const Text('Crear cuenta'),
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

class _EmailLoginFields extends StatelessWidget {
  const _EmailLoginFields({
    required this.emailController,
    required this.passwordController,
    required this.obscurePassword,
    required this.isEnabled,
    required this.isLoading,
    required this.validateEmail,
    required this.validatePassword,
    required this.onTogglePassword,
    required this.onSubmit,
    required this.onForgotPassword,
  });

  final TextEditingController emailController;
  final TextEditingController passwordController;
  final bool obscurePassword;
  final bool isEnabled;
  final bool isLoading;
  final FormFieldValidator<String> validateEmail;
  final FormFieldValidator<String> validatePassword;
  final VoidCallback onTogglePassword;
  final VoidCallback onSubmit;
  final VoidCallback onForgotPassword;

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppFocusScrollField(
            child: TextFormField(
              key: const ValueKey('login_email'),
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
                hintText: 'tu@email.com',
              ),
              validator: validateEmail,
              enabled: isEnabled,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppFocusScrollField(
            child: TextFormField(
              key: const ValueKey('login_password'),
              controller: passwordController,
              obscureText: obscurePassword,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Contraseña',
                hintText: '••••••••',
                suffixIcon: IconButton(
                  tooltip: obscurePassword
                      ? 'Mostrar contraseña'
                      : 'Ocultar contraseña',
                  onPressed: onTogglePassword,
                  icon: Icon(
                    obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: validatePassword,
              enabled: isEnabled,
              onFieldSubmitted: (_) => onSubmit(),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            key: const ValueKey('login_button'),
            onPressed: isEnabled ? onSubmit : null,
            child: isLoading
                ? SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  )
                : const Text('Entrar'),
          ),
          TextButton(
            key: const ValueKey('forgot_password_button'),
            onPressed: isEnabled ? onForgotPassword : null,
            child: const Text('¿Olvidaste tu contraseña?'),
          ),
        ],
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
