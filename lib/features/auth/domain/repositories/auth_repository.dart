import '../entities/auth_session.dart';

abstract class AuthRepository {
  String? get accessToken;

  Stream<AuthSession?> get sessionChanges;

  Future<AuthSession?> login({required String email, required String password});

  Future<AuthSession?> restoreSession();

  Future<AuthSession?> refreshSession();

  Future<void> logout();
}

class AuthRoleMismatchException implements Exception {
  const AuthRoleMismatchException(this.message);

  final String message;
}

class AuthSessionExpiredException implements Exception {
  const AuthSessionExpiredException();
}

class AuthInvalidResponseException implements Exception {
  const AuthInvalidResponseException([
    this.message = 'El servidor devolvió una sesión incompleta.',
  ]);

  final String message;
}
