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
      final resolvedError = _resolveLoginError(error);
      if (error is DioException) {
        debugPrint(
          'Login HTTP error -> status: ${error.response?.statusCode}, data: ${error.response?.data}',
        );
      }
      state = state.copyWith(isSubmitting: false, errorMessage: resolvedError);
    }
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AuthState();
  }

  void clearError() {
    if (state.errorMessage == null) return;
    state = state.copyWith(clearError: true);
  }

  String _resolveLoginError(Object error) {
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      final statusMessage = error.response?.statusMessage?.trim();
      final apiMessage = _extractApiMessage(error.response?.data);
      final dioMessage = error.message?.trim();

      final details = <String>[
        if (statusMessage != null && statusMessage.isNotEmpty) statusMessage,
        if (apiMessage != null && apiMessage.isNotEmpty) apiMessage,
        if (statusCode == null && dioMessage != null && dioMessage.isNotEmpty)
          dioMessage,
      ];

      if (statusCode == null) {
        if (details.isEmpty) {
          return 'No se pudo conectar con el servidor.';
        }
        return 'Error de red: ${details.join(' - ')}';
      }

      if (details.isEmpty) {
        return 'HTTP $statusCode al iniciar sesión.';
      }
      return 'HTTP $statusCode: ${details.join(' - ')}';
    }
    return 'No se pudo iniciar sesión. Intenta nuevamente.';
  }

  String? _extractApiMessage(Object? data) {
    if (data is String) {
      final text = data.trim();
      return text.isEmpty ? null : text;
    }
    if (data is Map) {
      final normalized = data.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      final candidates = <Object?>[
        normalized['message'],
        normalized['error'],
        normalized['detail'],
      ];
      for (final candidate in candidates) {
        final text = _toReadableText(candidate);
        if (text != null) return text;
      }
    }
    return null;
  }

  String? _toReadableText(Object? value) {
    if (value == null) return null;
    if (value is String) {
      final text = value.trim();
      return text.isEmpty ? null : text;
    }
    if (value is List) {
      final parts = value
          .map(_toReadableText)
          .whereType<String>()
          .where((part) => part.isNotEmpty)
          .toList();
      if (parts.isEmpty) return null;
      return parts.join(', ');
    }
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }
}
