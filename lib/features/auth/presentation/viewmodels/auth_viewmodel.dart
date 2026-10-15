import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';

import '../../../../core/network/dio_provider.dart';
import '../../../../core/network/problem_details.dart';
import '../../data/google_identity_client.dart';
import '../../data/repositories/api_auth_repository.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/profile_update.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../../notifications/data/notification_device_service.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final repository = ApiAuthRepository(dio: ref.read(dioProvider));
  ref.onDispose(repository.dispose);
  return repository;
});

final authViewModelProvider = NotifierProvider<AuthViewModel, AuthState>(
  AuthViewModel.new,
);

/// Whether the login screen should offer "Continuar con Google".
final googleSignInAvailableProvider = Provider<bool>((ref) {
  final isDisabled = ref.watch(
    authViewModelProvider.select((state) => state.isGoogleSignInDisabled),
  );
  return !isDisabled && ref.watch(googleIdentityClientProvider).isConfigured;
});

const String _sessionExpiredMessage =
    'Tu sesión venció. Inicia sesión nuevamente.';
const String _connectionErrorMessage =
    'No pudimos conectarnos. Revisa tu conexión e intenta nuevamente.';
const String _tooManyAttemptsMessage =
    'Demasiados intentos. Espera un momento y vuelve a intentar.';
const String _accountDisabledMessage =
    'Tu cuenta está desactivada. Escríbenos para ayudarte.';
const String _googleGenericErrorMessage =
    'No pudimos iniciar sesión con Google.';

enum AuthMethod { password, google, register }

@immutable
class AuthState {
  const AuthState({
    this.user,
    this.accessToken,
    this.isInitializing = false,
    this.pendingMethod,
    this.errorMessage,
    this.noticeMessage,
    this.needsProfileCompletion = false,
    this.isGoogleSignInDisabled = false,
  });

  final AppUser? user;
  final String? accessToken;
  final bool isInitializing;

  /// Sign-in method currently waiting for the backend, if any.
  final AuthMethod? pendingMethod;
  final String? errorMessage;

  /// Non-error message for the login screen, such as a deleted account.
  final String? noticeMessage;

  /// Set after a Google sign-up so the optional "Completa tu perfil" step is
  /// shown before Home.
  final bool needsProfileCompletion;

  /// Set when the backend answers 503 to `POST /auth/google`.
  final bool isGoogleSignInDisabled;

  bool get isAuthenticated => user != null && accessToken != null;

  bool get isSubmitting => pendingMethod != null;

  AuthState copyWith({
    AppUser? user,
    String? accessToken,
    bool? isInitializing,
    AuthMethod? pendingMethod,
    String? errorMessage,
    bool? needsProfileCompletion,
    bool? isGoogleSignInDisabled,
    bool clearPendingMethod = false,
    bool clearError = false,
    bool clearNotice = false,
    bool clearUser = false,
    bool clearToken = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      accessToken: clearToken ? null : (accessToken ?? this.accessToken),
      isInitializing: isInitializing ?? this.isInitializing,
      pendingMethod: clearPendingMethod
          ? null
          : (pendingMethod ?? this.pendingMethod),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      noticeMessage: clearNotice ? null : noticeMessage,
      needsProfileCompletion:
          needsProfileCompletion ?? this.needsProfileCompletion,
      isGoogleSignInDisabled:
          isGoogleSignInDisabled ?? this.isGoogleSignInDisabled,
    );
  }
}

/// Error raised by account actions that the screen shows next to the action.
class AuthActionException implements Exception {
  const AuthActionException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthViewModel extends Notifier<AuthState> {
  bool _isSigningOut = false;

  @override
  AuthState build() {
    final repository = ref.read(authRepositoryProvider);
    final subscription = repository.sessionChanges.listen(_onSessionChanged);
    ref.onDispose(subscription.cancel);
    unawaited(_restoreSession(repository));
    return const AuthState(isInitializing: true);
  }

  Future<void> _restoreSession(AuthRepository repository) async {
    try {
      final session = await repository.restoreSession();
      if (session == null) {
        if (state.isInitializing) {
          state = const AuthState();
        }
        return;
      }
      _applySession(session);
    } on AuthRoleMismatchException catch (error) {
      state = AuthState(errorMessage: error.message);
    } on AuthSessionExpiredException {
      state = const AuthState(errorMessage: _sessionExpiredMessage);
    } catch (error) {
      debugPrint('No se pudo restaurar la sesión: ${error.runtimeType}');
      if (state.isInitializing) {
        state = const AuthState();
      }
    }
  }

  void _onSessionChanged(AuthSession? session) {
    if (_isSigningOut) return;
    if (session != null) {
      _applySession(session);
      return;
    }
    if (!state.isAuthenticated) return;

    ref.read(notificationDeviceServiceProvider).clearLocalSession();
    state = const AuthState(errorMessage: _sessionExpiredMessage);
  }

  void _applySession(AuthSession session) {
    final tokenChanged = state.accessToken != session.accessToken;
    state = AuthState(
      user: session.user,
      accessToken: session.accessToken,
      // The repository also emits the session it returns, so the same session
      // can arrive twice. Keep the pending profile step in that case.
      needsProfileCompletion:
          session.isNewUser || (!tokenChanged && state.needsProfileCompletion),
    );
    if (tokenChanged) {
      unawaited(
        ref
            .read(notificationDeviceServiceProvider)
            .registerForSession(session.accessToken),
      );
    }
  }

  Future<void> login({required String email, required String password}) async {
    if (state.isSubmitting) return;

    state = state.copyWith(
      pendingMethod: AuthMethod.password,
      clearError: true,
      clearNotice: true,
    );

    final repo = ref.read(authRepositoryProvider);
    try {
      final session = await repo.login(email: email, password: password);
      if (session == null) {
        state = state.copyWith(
          clearPendingMethod: true,
          errorMessage: _invalidCredentialsMessage(),
        );
        return;
      }

      // Keep login and session restoration on the same path so the FCM token
      // is registered immediately after a fresh login as well.
      _applySession(session);
    } catch (error) {
      final resolvedError = _resolveLoginError(error);
      state = state.copyWith(
        clearPendingMethod: true,
        errorMessage: resolvedError,
      );
    }
  }

  Future<void> loginWithGoogle() async {
    if (state.isSubmitting) return;

    state = state.copyWith(
      pendingMethod: AuthMethod.google,
      clearError: true,
      clearNotice: true,
    );

    try {
      final idToken = await ref
          .read(googleIdentityClientProvider)
          .requestIdToken();
      if (idToken == null) {
        // The person closed the account picker: stay on Login, no message.
        state = state.copyWith(clearPendingMethod: true);
        return;
      }

      final session = await ref
          .read(authRepositoryProvider)
          .loginWithGoogle(idToken: idToken);
      if (session == null) {
        state = state.copyWith(
          clearPendingMethod: true,
          errorMessage: _googleGenericErrorMessage,
        );
        return;
      }
      _applySession(session);
    } catch (error) {
      if (error is GoogleIdentityException) {
        debugPrint('Google sign-in failed: ${error.description}');
      }
      final problem = error is DioException ? error.problemDetails : null;
      final isUnavailable =
          error is DioException &&
          resolveErrorStatusCode(error, details: problem) == 503;
      state = state.copyWith(
        clearPendingMethod: true,
        errorMessage: _resolveGoogleLoginError(error),
        isGoogleSignInDisabled: isUnavailable ? true : null,
      );
    }
  }

  /// Creates a customer account and signs in. Throws [AuthActionException]
  /// with a message for the registration form.
  Future<void> register({
    required String email,
    required String password,
    String? nickname,
  }) async {
    if (state.isSubmitting) return;

    state = state.copyWith(
      pendingMethod: AuthMethod.register,
      clearError: true,
      clearNotice: true,
    );
    try {
      final session = await ref
          .read(authRepositoryProvider)
          .register(email: email, password: password, nickname: nickname);
      if (session == null) {
        throw const AuthActionException(
          'No pudimos crear tu cuenta. Intenta nuevamente.',
        );
      }
      _applySession(session);
    } on AuthActionException {
      state = state.copyWith(clearPendingMethod: true);
      rethrow;
    } catch (error) {
      state = state.copyWith(clearPendingMethod: true);
      throw AuthActionException(_resolveRegisterError(error));
    }
  }

  /// Saves name and phone. Throws [AuthActionException] on failure.
  Future<void> updateProfile(ProfileUpdate update) async {
    if (update.isEmpty) {
      skipProfileCompletion();
      return;
    }

    final AppUser user;
    try {
      user = await ref.read(authRepositoryProvider).updateProfile(update);
    } catch (error) {
      throw AuthActionException(_resolveProfileError(error));
    }
    if (!state.isAuthenticated) return;
    state = state.copyWith(user: user, needsProfileCompletion: false);
  }

  /// "Ahora no" on the profile step shown after a Google sign-up.
  void skipProfileCompletion() {
    if (!state.needsProfileCompletion) return;
    state = state.copyWith(needsProfileCompletion: false);
  }

  /// Deletes the account and leaves the app on Login. Throws
  /// [AuthActionException] when the account could not be deleted.
  Future<void> deleteAccount() async {
    if (_isSigningOut) return;
    _isSigningOut = true;

    try {
      await ref.read(authRepositoryProvider).deleteAccount();
    } on AuthSessionExpiredException {
      _endSession(const AuthState(errorMessage: _sessionExpiredMessage));
      return;
    } on DioException catch (error) {
      final problem = error.problemDetails;
      if (resolveErrorStatusCode(error, details: problem) == 401) {
        _endSession(const AuthState(errorMessage: _sessionExpiredMessage));
        return;
      }
      throw AuthActionException(_resolveAccountDeletionError(error));
    } catch (_) {
      throw const AuthActionException(
        'No pudimos eliminar tu cuenta. Intenta nuevamente.',
      );
    } finally {
      _isSigningOut = false;
    }

    // notify-svc already removed the push tokens of the account.
    _endSession(const AuthState(noticeMessage: 'Tu cuenta fue eliminada.'));
    unawaited(ref.read(googleIdentityClientProvider).disconnect());
  }

  void _endSession(AuthState nextState) {
    ref.read(notificationDeviceServiceProvider).clearLocalSession();
    state = nextState;
  }

  Future<void> logout() async {
    if (_isSigningOut) return;

    _isSigningOut = true;
    final accessToken = state.accessToken;
    state = const AuthState();

    try {
      await Future.wait<void>([
        if (accessToken != null)
          ref
              .read(notificationDeviceServiceProvider)
              .unregisterForSession(accessToken),
        ref.read(authRepositoryProvider).logout(),
        // Without this the next Google sign-in reuses the same account and
        // there is no way to pick another one.
        ref.read(googleIdentityClientProvider).signOut(),
      ]);
    } finally {
      _isSigningOut = false;
    }
  }

  void clearError() {
    if (state.errorMessage == null) return;
    state = state.copyWith(clearError: true);
  }

  bool get _isGoogleOffered =>
      !state.isGoogleSignInDisabled &&
      ref.read(googleIdentityClientProvider).isConfigured;

  String _invalidCredentialsMessage() {
    // Accounts created with Google have no password and get the same 401.
    return _isGoogleOffered
        ? 'Correo o contraseña incorrectos. Si te registraste con Google, '
              'usa "Continuar con Google".'
        : 'Correo o contraseña incorrectos.';
  }

  String _resolveLoginError(Object error) {
    if (error is AuthRoleMismatchException) {
      return error.message;
    }
    if (error is AuthInvalidResponseException) {
      return error.message;
    }
    if (error is DioException) {
      final problem = error.problemDetails;
      final statusCode = resolveErrorStatusCode(error, details: problem);
      if (statusCode == null) {
        return _connectionErrorMessage;
      }

      if (statusCode == 400) {
        return _validationMessage(problem) ??
            'Revisa el correo y la contraseña.';
      }
      if (statusCode == 401) {
        return _invalidCredentialsMessage();
      }
      if (statusCode == 403) {
        if (_hasTitle(problem, 'Account disabled')) {
          return _accountDisabledMessage;
        }
        return 'Tu cuenta está inactiva o no tiene permisos para ingresar.';
      }
      if (statusCode == 429) {
        return _tooManyAttemptsMessage;
      }
      if (statusCode >= 500) {
        return 'El servidor de autenticación no responde correctamente.';
      }

      return safeProblemMessage(problem) ??
          'No se pudo iniciar sesión. Intenta nuevamente.';
    }
    return 'No se pudo iniciar sesión. Intenta nuevamente.';
  }

  String _resolveGoogleLoginError(Object error) {
    if (error is AuthRoleMismatchException) {
      return error.message;
    }
    if (error is! DioException) {
      return _googleGenericErrorMessage;
    }

    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (statusCode == null) return _connectionErrorMessage;
    if (statusCode == 401) {
      return 'No pudimos verificar tu cuenta de Google. Intenta de nuevo.';
    }
    if (statusCode == 403) {
      if (_hasTitle(problem, 'Email not verified')) {
        return 'Tu cuenta de Google no tiene el correo verificado.';
      }
      return _accountDisabledMessage;
    }
    if (statusCode == 409 && _hasTitle(problem, 'Account already linked')) {
      return 'Este correo ya está asociado a otra cuenta de Google.';
    }
    if (statusCode == 429) return _tooManyAttemptsMessage;
    if (statusCode == 503) {
      return 'El acceso con Google no está disponible por ahora.';
    }
    return _googleGenericErrorMessage;
  }

  String _resolveRegisterError(Object error) {
    if (error is AuthRoleMismatchException) {
      return error.message;
    }
    if (error is AuthInvalidResponseException) {
      return error.message;
    }
    if (error is! DioException) {
      return 'No pudimos crear tu cuenta. Intenta nuevamente.';
    }

    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (statusCode == null) return _connectionErrorMessage;
    if (statusCode == 400) {
      return switch (_problemField(problem)) {
        'password' => 'La contraseña debe tener al menos 8 caracteres.',
        'email' => 'Ingresa un correo válido.',
        _ => _validationMessage(problem) ?? 'Revisa los datos ingresados.',
      };
    }
    if (statusCode == 409) {
      return _isGoogleOffered
          ? 'Ya existe una cuenta con este correo. Inicia sesión o continúa '
                'con Google.'
          : 'Ya existe una cuenta con este correo. Inicia sesión.';
    }
    if (statusCode == 429) return _tooManyAttemptsMessage;
    if (statusCode >= 500) {
      return 'El servidor de autenticación no responde correctamente.';
    }
    return 'No pudimos crear tu cuenta. Intenta nuevamente.';
  }

  String _resolveProfileError(Object error) {
    if (error is AuthSessionExpiredException) return _sessionExpiredMessage;
    if (error is! DioException) {
      return 'No pudimos guardar tus datos. Intenta nuevamente.';
    }

    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (statusCode == null) return _connectionErrorMessage;
    if (statusCode == 400) {
      return _validationMessage(problem) ??
          switch (_problemField(problem)) {
            'nickname' => 'El nombre debe tener entre 1 y 255 caracteres.',
            'phone' => 'El teléfono debe tener entre 5 y 20 caracteres.',
            _ => 'Revisa los datos ingresados.',
          };
    }
    if (statusCode == 401) return _sessionExpiredMessage;
    if (statusCode == 429) return _tooManyAttemptsMessage;
    return 'No pudimos guardar tus datos. Intenta nuevamente.';
  }

  String _resolveAccountDeletionError(DioException error) {
    final problem = error.problemDetails;
    final statusCode = resolveErrorStatusCode(error, details: problem);
    if (statusCode == null) return _connectionErrorMessage;
    if (statusCode == 409) {
      return 'Las cuentas de comercio o repartidor se dan de baja desde '
          'soporte. Escríbenos para ayudarte.';
    }
    if (statusCode == 429) return _tooManyAttemptsMessage;
    return 'No pudimos eliminar tu cuenta. Intenta nuevamente.';
  }

  bool _hasTitle(ProblemDetails? problem, String title) {
    return problem?.title?.trim().toLowerCase() == title.toLowerCase();
  }

  /// Validation errors (400) carry a `message` that is already in Spanish.
  String? _validationMessage(ProblemDetails? problem) {
    final message = problem?.extensions['message'];
    if (message is String && message.trim().isNotEmpty) return message.trim();
    return problem?.firstViolationMessage;
  }

  String? _problemField(ProblemDetails? problem) {
    final field = problem?.extensions['field'];
    if (field is String && field.trim().isNotEmpty) return field.trim();

    final invalidParams = problem?.extensions['invalid-params'];
    if (invalidParams is List && invalidParams.isNotEmpty) {
      final first = invalidParams.first;
      if (first is Map) {
        final name = first['name'] ?? first['field'];
        if (name is String && name.trim().isNotEmpty) return name.trim();
      }
    }
    for (final violation in problem?.violations ?? const <ProblemViolation>[]) {
      final path = violation.path?.trim();
      if (path != null && path.isNotEmpty) return path;
    }
    return null;
  }
}
