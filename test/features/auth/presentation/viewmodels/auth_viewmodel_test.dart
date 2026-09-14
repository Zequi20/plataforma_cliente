import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/auth/domain/entities/auth_session.dart';
import 'package:y4pido_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/notifications/data/notification_device_service.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_user.dart';

void main() {
  test('registers the device after a fresh login', () async {
    final registrar = _FakeRegistrar();
    final container = ProviderContainer(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(_SuccessfulAuthRepository()),
        notificationDeviceServiceProvider.overrideWithValue(registrar),
      ],
    );
    addTearDown(container.dispose);

    container.read(authViewModelProvider);
    await Future<void>.delayed(Duration.zero);
    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'user@example.com', password: 'Password123!');

    expect(registrar.registeredToken, 'access-fresh');
  });

  test('401 login errors use a clear incorrect credentials message', () async {
    final container = ProviderContainer(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(
          const _UnauthorizedAuthRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    container.read(authViewModelProvider);
    await Future<void>.delayed(Duration.zero);
    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'user@example.com', password: 'WrongPassword!');

    final state = container.read(authViewModelProvider);
    expect(state.isAuthenticated, isFalse);
    expect(state.isSubmitting, isFalse);
    expect(state.errorMessage, 'Usuario o contraseña incorrectos.');
  });

  test('courier accounts receive the customer app explanation', () async {
    final container = ProviderContainer(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(
          const _CourierAuthRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    container.read(authViewModelProvider);
    await Future<void>.delayed(Duration.zero);
    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'courier@example.com', password: 'Password123!');

    final state = container.read(authViewModelProvider);
    expect(state.isAuthenticated, isFalse);
    expect(
      state.errorMessage,
      'Esta es la app para clientes. Tu cuenta es de repartidor; '
      'usa la app de repartidores para iniciar sesión.',
    );
  });
}

class _FakeRegistrar implements NotificationDeviceRegistrar {
  String? registeredToken;

  @override
  Future<void> registerForSession(String accessToken) async {
    registeredToken = accessToken;
  }

  @override
  Future<void> unregisterForSession(String accessToken) async {}

  @override
  void clearLocalSession() {}
}

class _SuccessfulAuthRepository implements AuthRepository {
  final _session = const AuthSession(
    user: AppUser(email: 'user@example.com', role: AppRole.customer),
    accessToken: 'access-fresh',
  );

  @override
  String? get accessToken => null;
  @override
  Stream<AuthSession?> get sessionChanges => const Stream<AuthSession?>.empty();
  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) async => _session;
  @override
  Future<void> logout() async {}
  @override
  Future<AuthSession?> refreshSession() async => null;
  @override
  Future<AuthSession?> restoreSession() async => null;
}

class _UnauthorizedAuthRepository implements AuthRepository {
  const _UnauthorizedAuthRepository();

  @override
  String? get accessToken => null;

  @override
  Stream<AuthSession?> get sessionChanges => const Stream<AuthSession?>.empty();

  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) async {
    final request = RequestOptions(path: '/auth/login');
    throw DioException.badResponse(
      statusCode: 401,
      requestOptions: request,
      response: Response<Object?>(
        requestOptions: request,
        statusCode: 401,
        data: const <String, Object?>{
          'title': 'Unauthorized',
          'detail': 'Invalid email or password',
          'status': 401,
        },
      ),
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSession?> refreshSession() async => null;

  @override
  Future<AuthSession?> restoreSession() async => null;
}

class _CourierAuthRepository implements AuthRepository {
  const _CourierAuthRepository();

  @override
  String? get accessToken => null;

  @override
  Stream<AuthSession?> get sessionChanges => const Stream<AuthSession?>.empty();

  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) {
    throw const AuthRoleMismatchException(
      'Esta es la app para clientes. Tu cuenta es de repartidor; '
      'usa la app de repartidores para iniciar sesión.',
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSession?> refreshSession() async => null;

  @override
  Future<AuthSession?> restoreSession() async => null;
}
