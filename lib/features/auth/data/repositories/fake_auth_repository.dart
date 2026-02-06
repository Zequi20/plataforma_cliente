import '../../domain/entities/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  const FakeAuthRepository({
    this.artificialDelay = const Duration(milliseconds: 350),
  });

  final Duration artificialDelay;

  @override
  Future<AppUser?> login({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(artificialDelay);

    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      return null;
    }

    return AppUser(email: normalizedEmail);
  }

  @override
  Future<void> logout() async {
    return;
  }
}
