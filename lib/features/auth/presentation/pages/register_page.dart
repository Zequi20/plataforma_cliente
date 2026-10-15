import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../widgets/auth_message_banner.dart';
import '../widgets/privacy_policy_link.dart';

/// Minimal sign-up: name (optional), email and password. The phone is asked
/// later, when it is needed.
class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Ingresa tu correo electrónico.';
    if (!v.contains('@')) return 'Ingresa un correo válido.';
    return null;
  }

  String? _validatePassword(String? value) {
    if ((value ?? '').length < 8) {
      return 'La contraseña debe tener al menos 8 caracteres.';
    }
    return null;
  }

  Future<void> _submit() async {
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    setState(() => _errorMessage = null);
    try {
      await ref
          .read(authViewModelProvider.notifier)
          .register(
            email: _emailController.text,
            password: _passwordController.text,
            nickname: _nameController.text,
          );
    } on AuthActionException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
      return;
    }
    if (!mounted) return;
    // The session is open: AuthGate already shows Home under this route.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final isSubmitting = ref.watch(
      authViewModelProvider.select((state) => state.isSubmitting),
    );
    final theme = Theme.of(context);
    final errorMessage = _errorMessage;

    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: appKeyboardAwareScrollPadding(context, AppInsets.screen),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.formMaxWidth,
              ),
              child: Card(
                child: Padding(
                  padding: AppInsets.card,
                  child: Form(
                    key: _formKey,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Crea tu cuenta para pedir',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'Solo necesitas tu correo y una contraseña.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          if (errorMessage != null) ...[
                            AuthMessageBanner(
                              key: const ValueKey('register_error'),
                              message: errorMessage,
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                          AppFocusScrollField(
                            child: TextFormField(
                              key: const ValueKey('register_name'),
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.name],
                              decoration: const InputDecoration(
                                labelText: 'Nombre (opcional)',
                                hintText: 'Cómo quieres que te llamemos',
                              ),
                              enabled: !isSubmitting,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppFocusScrollField(
                            child: TextFormField(
                              key: const ValueKey('register_email'),
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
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
                              key: const ValueKey('register_password'),
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              autofillHints: const [AutofillHints.newPassword],
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                helperText: 'Al menos 8 caracteres.',
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'Mostrar contraseña'
                                      : 'Ocultar contraseña',
                                  onPressed: () => setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  }),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: _validatePassword,
                              enabled: !isSubmitting,
                              onFieldSubmitted: (_) => _submit(),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton(
                            key: const ValueKey('register_button'),
                            onPressed: isSubmitting ? null : _submit,
                            child: isSubmitting
                                ? SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: theme.colorScheme.onPrimary,
                                    ),
                                  )
                                : const Text('Crear cuenta'),
                          ),
                          if (isPrivacyPolicyConfigured) ...[
                            const SizedBox(height: AppSpacing.sm),
                            TextButton(
                              onPressed: () => openPrivacyPolicy(context),
                              child: const Text('Política de privacidad'),
                            ),
                          ],
                        ],
                      ),
                    ),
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
