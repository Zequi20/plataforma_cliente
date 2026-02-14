import '../entities/auth_session.dart';

abstract class AuthRepository {
  String? get accessToken;

  Future<AuthSession?> login({required String email, required String password});

  Future<void> logout();
}
