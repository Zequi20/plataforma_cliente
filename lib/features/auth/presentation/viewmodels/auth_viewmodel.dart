import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';

import '../../../../core/network/dio_provider.dart';
import '../../data/repositories/api_auth_repository.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return ApiAuthRepository(dio: ref.read(dioProvider));
});

final authViewModelProvider = NotifierProvider<AuthViewModel, AuthState>(
  AuthViewModel.new,
);

@immutable
class AuthState {
  const AuthState({
    this.user,
    this.accessToken,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final AppUser? user;
  final String? accessToken;
  final bool isSubmitting;
  final String? errorMessage;

  bool get isAuthenticated => user != null && accessToken != null;

  AuthState copyWith({
    AppUser? user,
    String? accessToken,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    bool clearUser = false,
    bool clearToken = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      accessToken: clearToken ? null : (accessToken ?? this.accessToken),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthViewModel extends Notifier<AuthState> {
  @override
  AuthState build() {
    return const AuthState();
  }

  Future<void> login({required String email, required String password}) async {
    if (state.isSubmitting) return;

    state = state.copyWith(isSubmitting: true, clearError: true);

    final repo = ref.read(authRepositoryProvider);
    try {
      final session = await repo.login(email: email, password: password);
      if (session == null) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: 'Usuario o contraseña inválidos.',
        );
        return;
      }

      state = state.copyWith(
        user: session.user,
        accessToken: session.accessToken,
        isSubmitting: false,
        clearError: true,
      );
    } catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: _resolveLoginError(error),
      );
    }
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AuthState();
  }

  String _resolveLoginError(Object error) {
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (statusCode == null) {
        return 'No se pudo conectar con el servidor.';
      }
      if (statusCode >= 500) {
        return 'El servidor no responde correctamente.';
      }
    }
    return 'No se pudo iniciar sesión. Intenta nuevamente.';
  }
}
