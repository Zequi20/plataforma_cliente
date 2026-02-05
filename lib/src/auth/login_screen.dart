import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'session_controller.dart';
import '../ui/platform.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.sessionController});

  final SessionController sessionController;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formState = _formKey.currentState;
    if (formState == null) return;

    setState(() {
      _errorMessage = null;
    });

    if (!formState.validate()) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final ok = await widget.sessionController.login(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (!mounted) return;
      if (!ok) {
        setState(() {
          _errorMessage = 'Usuario o contraseña inválidos.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isApplePlatform) {
      return _buildCupertino(context);
    }
    return _buildMaterial(context);
  }

  Widget _buildMaterial(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar sesión')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Bienvenido a Y4Pido',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      key: const ValueKey('login_email'),
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final v = value?.trim() ?? '';
                        if (v.isEmpty) return 'Ingresa tu email.';
                        if (!v.contains('@')) return 'Email inválido.';
                        return null;
                      },
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('login_password'),
                      controller: _passwordController,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(
                        labelText: 'Contraseña',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final v = value ?? '';
                        if (v.isEmpty) return 'Ingresa tu contraseña.';
                        if (v.length < 4) return 'Mínimo 4 caracteres.';
                        return null;
                      },
                      enabled: !_isSubmitting,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 16),
                    if (_errorMessage != null)
                      Text(
                        _errorMessage!,
                        style: TextStyle(color: colorScheme.error),
                        textAlign: TextAlign.center,
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const ValueKey('login_button'),
                      onPressed: _isSubmitting ? null : _submit,
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Entrar'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Demo: cualquier email válido y contraseña (>=4).',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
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

  Widget _buildCupertino(BuildContext context) {
    final errorColor = CupertinoColors.systemRed.resolveFrom(context);
    final secondaryLabel = CupertinoColors.secondaryLabel.resolveFrom(context);
    final captionStyle = CupertinoTheme.of(context).textTheme.textStyle.copyWith(
          color: secondaryLabel,
          fontSize: 13,
        );

    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('Iniciar sesión'),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const SizedBox(height: 24),
                Text(
                  'Bienvenido a Y4Pido',
                  textAlign: TextAlign.center,
                  style: CupertinoTheme.of(context)
                      .textTheme
                      .navLargeTitleTextStyle,
                ),
                const SizedBox(height: 20),
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CupertinoFormSection.insetGrouped(
                        header: const Text('Acceso'),
                        children: [
                          CupertinoTextFormFieldRow(
                            key: const ValueKey('login_email'),
                            controller: _emailController,
                            prefix: const Text('Email'),
                            placeholder: 'usuario@correo.com',
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            enabled: !_isSubmitting,
                            validator: (value) {
                              final v = value?.trim() ?? '';
                              if (v.isEmpty) return 'Ingresa tu email.';
                              if (!v.contains('@')) return 'Email inválido.';
                              return null;
                            },
                          ),
                          CupertinoTextFormFieldRow(
                            key: const ValueKey('login_password'),
                            controller: _passwordController,
                            prefix: const Text('Contraseña'),
                            placeholder: '••••',
                            obscureText: true,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            enabled: !_isSubmitting,
                            validator: (value) {
                              final v = value ?? '';
                              if (v.isEmpty) return 'Ingresa tu contraseña.';
                              if (v.length < 4) return 'Mínimo 4 caracteres.';
                              return null;
                            },
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ],
                      ),
                      if (_errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: errorColor),
                          ),
                        ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: CupertinoButton.filled(
                          key: const ValueKey('login_button'),
                          onPressed: _isSubmitting ? null : _submit,
                          child: _isSubmitting
                              ? const CupertinoActivityIndicator()
                              : const Text('Entrar'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Demo: cualquier email válido y contraseña (>=4).',
                        textAlign: TextAlign.center,
                        style: captionStyle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
