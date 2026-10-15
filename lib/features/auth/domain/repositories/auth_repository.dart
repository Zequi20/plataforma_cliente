import '../entities/app_user.dart';
import '../entities/auth_session.dart';
import '../entities/profile_update.dart';

abstract class AuthRepository {
  String? get accessToken;

  Stream<AuthSession?> get sessionChanges;

  Future<AuthSession?> login({required String email, required String password});

  /// Creates a customer account. The backend rejects `role` and `merchantId`
  /// from anonymous callers, so they are never sent.
  Future<AuthSession?> register({
    required String email,
    required String password,
    String? nickname,
  });

  Future<AuthSession?> loginWithGoogle({required String idToken});

  Future<AuthSession?> restoreSession();

  Future<AuthSession?> refreshSession();

  Future<AppUser> updateProfile(ProfileUpdate update);

  /// Deletes the account on the backend and drops the local session.
  Future<void> deleteAccount();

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
