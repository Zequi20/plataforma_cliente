import '../../domain/entities/app_role.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/entities/profile_update.dart';
import '../../domain/repositories/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  const FakeAuthRepository({
    this.artificialDelay = const Duration(milliseconds: 350),
  });

  final Duration artificialDelay;

  @override
  String? get accessToken => null;

  @override
  Stream<AuthSession?> get sessionChanges => const Stream<AuthSession?>.empty();

  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(artificialDelay);

    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      return null;
    }

    return _customerSession(normalizedEmail);
  }

  @override
  Future<AuthSession?> register({
    required String email,
    required String password,
    String? nickname,
  }) async {
    await Future<void>.delayed(artificialDelay);
    return _customerSession(email.trim(), nickname: nickname?.trim());
  }

  @override
  Future<AuthSession?> loginWithGoogle({required String idToken}) async {
    await Future<void>.delayed(artificialDelay);
    return _customerSession('google@example.com', nickname: 'Cliente Google');
  }

  @override
  Future<AppUser> updateProfile(ProfileUpdate update) async {
    await Future<void>.delayed(artificialDelay);
    return AppUser(
      email: 'customer@example.com',
      role: AppRole.customer,
      nickname: update.nickname,
      phone: update.phone,
    );
  }

  @override
  Future<void> deleteAccount() async {
    await Future<void>.delayed(artificialDelay);
  }

  @override
  Future<void> logout() async {
    return;
  }

  @override
  Future<AuthSession?> refreshSession() async => null;

  @override
  Future<AuthSession?> restoreSession() async => null;

  AuthSession _customerSession(String email, {String? nickname}) {
    return AuthSession(
      user: AppUser(
        email: email,
        role: AppRole.customer,
        nickname: nickname,
        availableRoles: const <AppRole>[AppRole.customer],
      ),
      accessToken: 'fake-access-token',
    );
  }
}
