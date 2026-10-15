import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/auth/data/google_identity_client.dart';
import 'package:y4pido_app/features/auth/domain/entities/auth_session.dart';
import 'package:y4pido_app/features/auth/domain/entities/profile_update.dart';
import 'package:y4pido_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/notifications/data/notification_device_service.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_user.dart';

void main() {
  Future<ProviderContainer> createContainer({
    required AuthRepository repository,
    _FakeGoogleIdentityClient? google,
    _FakeRegistrar? registrar,
  }) async {
    final container = ProviderContainer(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(repository),
        googleIdentityClientProvider.overrideWithValue(
          google ?? _FakeGoogleIdentityClient(isConfigured: false),
        ),
        notificationDeviceServiceProvider.overrideWithValue(
          registrar ?? _FakeRegistrar(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(authViewModelProvider);
    await Future<void>.delayed(Duration.zero);
    return container;
  }

  test('registers the device after a fresh login', () async {
    final registrar = _FakeRegistrar();
    final container = await createContainer(
      repository: _ScriptedAuthRepository(),
      registrar: registrar,
    );

    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'user@example.com', password: 'Password123!');

    expect(registrar.registeredToken, 'access-fresh');
  });

  test('401 login errors use a clear incorrect credentials message', () async {
    final container = await createContainer(
      repository: _ScriptedAuthRepository(loginError: _dioError(401)),
    );

    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'user@example.com', password: 'WrongPassword!');

    final state = container.read(authViewModelProvider);
    expect(state.isAuthenticated, isFalse);
    expect(state.isSubmitting, isFalse);
    expect(state.errorMessage, 'Correo o contraseña incorrectos.');
  });

  test('401 points to Google when Google sign-in is offered', () async {
    final container = await createContainer(
      repository: _ScriptedAuthRepository(loginError: _dioError(401)),
      google: _FakeGoogleIdentityClient(),
    );

    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'user@example.com', password: 'WrongPassword!');

    expect(
      container.read(authViewModelProvider).errorMessage,
      'Correo o contraseña incorrectos. Si te registraste con Google, '
      'usa "Continuar con Google".',
    );
  });

  test('courier accounts receive the customer app explanation', () async {
    const message =
        'Esta es la app para clientes. Tu cuenta es de repartidor; '
        'usa la app de repartidores para iniciar sesión.';
    final container = await createContainer(
      repository: _ScriptedAuthRepository(
        loginError: const AuthRoleMismatchException(message),
      ),
    );

    await container
        .read(authViewModelProvider.notifier)
        .login(email: 'courier@example.com', password: 'Password123!');

    final state = container.read(authViewModelProvider);
    expect(state.isAuthenticated, isFalse);
    expect(state.errorMessage, message);
  });

  test('a Google sign-up asks for the optional profile step', () async {
    final repository = _ScriptedAuthRepository(googleIsNewUser: true);
    final google = _FakeGoogleIdentityClient();
    final container = await createContainer(
      repository: repository,
      google: google,
    );
    final viewModel = container.read(authViewModelProvider.notifier);

    await viewModel.loginWithGoogle();

    expect(repository.googleIdTokens, <String>['google-id-token']);
    expect(container.read(authViewModelProvider).isAuthenticated, isTrue);
    expect(
      container.read(authViewModelProvider).needsProfileCompletion,
      isTrue,
    );

    viewModel.skipProfileCompletion();

    expect(
      container.read(authViewModelProvider).needsProfileCompletion,
      isFalse,
    );
  });

  test('closing the Google picker stays on login without a message', () async {
    final repository = _ScriptedAuthRepository();
    final container = await createContainer(
      repository: repository,
      google: _FakeGoogleIdentityClient(idToken: null),
    );

    await container.read(authViewModelProvider.notifier).loginWithGoogle();

    final state = container.read(authViewModelProvider);
    expect(state.isAuthenticated, isFalse);
    expect(state.isSubmitting, isFalse);
    expect(state.errorMessage, isNull);
    expect(repository.googleIdTokens, isEmpty);
  });

  test('a 503 from Google sign-in hides the Google button', () async {
    final container = await createContainer(
      repository: _ScriptedAuthRepository(
        googleError: _dioError(503, title: 'Google sign-in unavailable'),
      ),
      google: _FakeGoogleIdentityClient(),
    );
    expect(container.read(googleSignInAvailableProvider), isTrue);

    await container.read(authViewModelProvider.notifier).loginWithGoogle();

    expect(
      container.read(authViewModelProvider).errorMessage,
      'El acceso con Google no está disponible por ahora.',
    );
    expect(container.read(googleSignInAvailableProvider), isFalse);
  });

  test('Google errors are mapped by status and title', () async {
    final container = await createContainer(
      repository: _ScriptedAuthRepository(
        googleError: _dioError(409, title: 'Account already linked'),
      ),
      google: _FakeGoogleIdentityClient(),
    );

    await container.read(authViewModelProvider.notifier).loginWithGoogle();

    expect(
      container.read(authViewModelProvider).errorMessage,
      'Este correo ya está asociado a otra cuenta de Google.',
    );
  });

  test('saving the profile updates the user and ends the step', () async {
    final repository = _ScriptedAuthRepository(googleIsNewUser: true);
    final container = await createContainer(
      repository: repository,
      google: _FakeGoogleIdentityClient(),
    );
    final viewModel = container.read(authViewModelProvider.notifier);
    await viewModel.loginWithGoogle();

    await viewModel.updateProfile(
      const ProfileUpdate(
        nickname: 'Ana',
        phone: '0981123456',
        includesNickname: true,
        includesPhone: true,
      ),
    );

    final state = container.read(authViewModelProvider);
    expect(repository.profileUpdates.single.toJson(), <String, Object?>{
      'nickname': 'Ana',
      'phone': '0981123456',
    });
    expect(state.user?.firstName, 'Ana');
    expect(state.user?.phone, '0981123456');
    expect(state.needsProfileCompletion, isFalse);
  });

  test('logout also signs out of Google', () async {
    final google = _FakeGoogleIdentityClient();
    final container = await createContainer(
      repository: _ScriptedAuthRepository(),
      google: google,
    );
    final viewModel = container.read(authViewModelProvider.notifier);
    await viewModel.login(email: 'user@example.com', password: 'secret');

    await viewModel.logout();

    expect(google.signOutCalls, 1);
    expect(container.read(authViewModelProvider).isAuthenticated, isFalse);
  });

  test('deleting the account returns to login with a confirmation', () async {
    final google = _FakeGoogleIdentityClient();
    final registrar = _FakeRegistrar();
    final repository = _ScriptedAuthRepository();
    final container = await createContainer(
      repository: repository,
      google: google,
      registrar: registrar,
    );
    final viewModel = container.read(authViewModelProvider.notifier);
    await viewModel.login(email: 'user@example.com', password: 'secret');

    await viewModel.deleteAccount();

    final state = container.read(authViewModelProvider);
    expect(repository.deleteCalls, 1);
    expect(state.isAuthenticated, isFalse);
    expect(state.noticeMessage, 'Tu cuenta fue eliminada.');
    expect(state.errorMessage, isNull);
    expect(registrar.clearCalls, 1);
    expect(google.disconnectCalls, 1);
  });

  test('accounts that need support to be deleted stay signed in', () async {
    final container = await createContainer(
      repository: _ScriptedAuthRepository(
        deleteError: _dioError(409, title: 'Account deletion requires support'),
      ),
    );
    final viewModel = container.read(authViewModelProvider.notifier);
    await viewModel.login(email: 'user@example.com', password: 'secret');

    await expectLater(
      viewModel.deleteAccount(),
      throwsA(
        isA<AuthActionException>().having(
          (error) => error.message,
          'message',
          contains('soporte'),
        ),
      ),
    );
    expect(container.read(authViewModelProvider).isAuthenticated, isTrue);
  });
}

DioException _dioError(int statusCode, {String? title}) {
  final request = RequestOptions(path: '/auth');
  return DioException.badResponse(
    statusCode: statusCode,
    requestOptions: request,
    response: Response<Object?>(
      requestOptions: request,
      statusCode: statusCode,
      data: <String, Object?>{
        'title': title ?? 'Error',
        'detail': 'Backend detail in English',
        'status': statusCode,
      },
    ),
  );
}

class _FakeRegistrar implements NotificationDeviceRegistrar {
  String? registeredToken;
  int clearCalls = 0;

  @override
  Future<void> registerForSession(String accessToken) async {
    registeredToken = accessToken;
  }

  @override
  Future<void> unregisterForSession(String accessToken) async {}

  @override
  void clearLocalSession() {
    clearCalls += 1;
  }
}

class _FakeGoogleIdentityClient implements GoogleIdentityClient {
  _FakeGoogleIdentityClient({
    this.isConfigured = true,
    this.idToken = 'google-id-token',
  });

  @override
  final bool isConfigured;
  final String? idToken;
  int signOutCalls = 0;
  int disconnectCalls = 0;

  @override
  Future<String?> requestIdToken() async => idToken;

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
  }

  @override
  Future<void> disconnect() async {
    disconnectCalls += 1;
  }
}

class _ScriptedAuthRepository implements AuthRepository {
  _ScriptedAuthRepository({
    this.loginError,
    this.googleError,
    this.deleteError,
    this.googleIsNewUser = false,
  });

  final Object? loginError;
  final Object? googleError;
  final Object? deleteError;
  final bool googleIsNewUser;
  final List<String> googleIdTokens = <String>[];
  final List<ProfileUpdate> profileUpdates = <ProfileUpdate>[];
  int deleteCalls = 0;

  static const AppUser _user = AppUser(
    email: 'user@example.com',
    role: AppRole.customer,
  );

  @override
  String? get accessToken => null;

  @override
  Stream<AuthSession?> get sessionChanges => const Stream<AuthSession?>.empty();

  @override
  Future<AuthSession?> login({
    required String email,
    required String password,
  }) async {
    final error = loginError;
    if (error != null) throw error;
    return const AuthSession(user: _user, accessToken: 'access-fresh');
  }

  @override
  Future<AuthSession?> register({
    required String email,
    required String password,
    String? nickname,
  }) async {
    return const AuthSession(user: _user, accessToken: 'access-register');
  }

  @override
  Future<AuthSession?> loginWithGoogle({required String idToken}) async {
    googleIdTokens.add(idToken);
    final error = googleError;
    if (error != null) throw error;
    return AuthSession(
      user: _user,
      accessToken: 'access-google',
      isNewUser: googleIsNewUser,
    );
  }

  @override
  Future<AppUser> updateProfile(ProfileUpdate update) async {
    profileUpdates.add(update);
    return _user.copyWith(nickname: update.nickname, phone: update.phone);
  }

  @override
  Future<void> deleteAccount() async {
    deleteCalls += 1;
    final error = deleteError;
    if (error != null) throw error;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSession?> refreshSession() async => null;

  @override
  Future<AuthSession?> restoreSession() async => null;
}
