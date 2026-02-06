import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Ingresa tu email.';
    if (!v.contains('@')) return 'Email inválido.';
    return null;
  }

  String? _validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Ingresa tu contraseña.';
    if (v.length < 4) return 'Mínimo 4 caracteres.';
    return null;
  }

  Future<void> _submit() async {
    final formState = _formKey.currentState;
    if (formState == null) return;
    if (!formState.validate()) return;

    await ref.read(authViewModelProvider.notifier).login(
          email: _emailController.text,
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authViewModelProvider);
    final isSubmitting = authState.isSubmitting;
    final errorMessage = authState.errorMessage;

    return _buildMaterial(
      context,
      isSubmitting: isSubmitting,
      errorMessage: errorMessage,
    );
  }

  Widget _buildMaterial(
    BuildContext context, {
    required bool isSubmitting,
    required String? errorMessage,
  }) {
    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar sesión')),
      body: SafeArea(
        child: _buildCenteredBody(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _buildMaterialForm(
              context,
              isSubmitting: isSubmitting,
              errorMessage: errorMessage,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMaterialForm(
    BuildContext context, {
    required bool isSubmitting,
    required String? errorMessage,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Form(
      key: _formKey,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTitle(theme.textTheme.headlineSmall),
          const SizedBox(height: 24),
          _buildMaterialEmailField(isSubmitting: isSubmitting),
          const SizedBox(height: 12),
          _buildMaterialPasswordField(isSubmitting: isSubmitting),
          const SizedBox(height: 16),
          if (errorMessage != null)
            _buildErrorText(
              message: errorMessage,
              style: TextStyle(color: colorScheme.error),
            ),
          const SizedBox(height: 12),
          _buildMaterialSubmitButton(isSubmitting: isSubmitting),
          const SizedBox(height: 12),
          _buildDemoCaption(theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildCenteredBody({required Widget child}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: child,
      ),
    );
  }

  Widget _buildTitle(TextStyle? style) {
    return Text(
      'Bienvenido a Y4Pido',
      textAlign: TextAlign.center,
      style: style,
    );
  }

  Widget _buildDemoCaption(TextStyle? style) {
    return Text(
      'Demo: cualquier email válido y contraseña (>=4).',
      textAlign: TextAlign.center,
      style: style,
    );
  }

  Widget _buildErrorText({
    required String message,
    required TextStyle style,
  }) {
    return Text(
      message,
      textAlign: TextAlign.center,
      style: style,
    );
  }

  Widget _buildMaterialEmailField({required bool isSubmitting}) {
    return TextFormField(
      key: const ValueKey('login_email'),
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(
        labelText: 'Email',
        border: OutlineInputBorder(),
      ),
      validator: _validateEmail,
      enabled: !isSubmitting,
    );
  }

  Widget _buildMaterialPasswordField({required bool isSubmitting}) {
    return TextFormField(
      key: const ValueKey('login_password'),
      controller: _passwordController,
      obscureText: true,
      autofillHints: const [AutofillHints.password],
      decoration: const InputDecoration(
        labelText: 'Contraseña',
        border: OutlineInputBorder(),
      ),
      validator: _validatePassword,
      enabled: !isSubmitting,
      onFieldSubmitted: (_) => _submit(),
    );
  }

  Widget _buildMaterialSubmitButton({required bool isSubmitting}) {
    return FilledButton(
      key: const ValueKey('login_button'),
      onPressed: isSubmitting ? null : _submit,
      child: isSubmitting
          ? const SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Text('Entrar'),
    );
  }
}
