import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/app/y4pido_app.dart';
import 'package:y4pido_app/features/auth/data/google_identity_client.dart';
import 'package:y4pido_app/features/auth/data/repositories/fake_auth_repository.dart';
import 'package:y4pido_app/features/auth/domain/entities/auth_session.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/catalog/data/repositories/fake_catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/notifications/data/notification_device_service.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    FakeAuthRepository authRepository = const _RecordingAuthRepository(),
    bool googleConfigured = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          googleIdentityClientProvider.overrideWithValue(
            _FakeGoogleIdentityClient(isConfigured: googleConfigured),
          ),
          notificationDeviceServiceProvider.overrideWithValue(_NoopRegistrar()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(artificialDelay: Duration.zero),
          ),
          ordersRepositoryProvider.overrideWithValue(
            FakeOrdersRepository(artificialDelay: Duration.zero),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> loginWithEmail(WidgetTester tester, {String password = 'abc'}) {
    return tester
        .enterText(
          find.byKey(const ValueKey('login_email')),
          'user@example.com',
        )
        .then((_) async {
          await tester.enterText(
            find.byKey(const ValueKey('login_password')),
            password,
          );
          // Focusing a field scrolls the form; let it settle before tapping.
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const ValueKey('login_button')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('login_button')));
          await tester.pumpAndSettle();
        });
  }

  testWidgets('login offers Google first and the email form on demand', (
    tester,
  ) async {
    await pumpApp(tester, googleConfigured: true);

    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(find.byKey(const ValueKey('login_email')), findsNothing);
    expect(find.text('Crear cuenta'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('login_with_email_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login_email')), findsOneWidget);
  });

  testWidgets('login accepts passwords shorter than 8 characters', (
    tester,
  ) async {
    await pumpApp(tester);

    // Without Google configured the email form is shown directly.
    expect(find.byKey(const ValueKey('google_sign_in_button')), findsNothing);
    await loginWithEmail(tester, password: 'abc');

    expect(find.text('¡Hola!'), findsOneWidget);
  });

  testWidgets('a Google sign-up can skip the profile step', (tester) async {
    await pumpApp(tester, googleConfigured: true);

    await tester.tap(find.byKey(const ValueKey('google_sign_in_button')));
    await tester.pumpAndSettle();

    expect(find.text('Completa tu perfil'), findsOneWidget);
    final nameField = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('profile_name')),
        matching: find.byType(EditableText),
      ),
    );
    expect(nameField.controller.text, 'Cliente Google');

    await tester.tap(find.byKey(const ValueKey('profile_skip_button')));
    await tester.pumpAndSettle();

    expect(find.text('¡Hola, Cliente!'), findsOneWidget);
  });

  testWidgets('logout from Cuenta asks for confirmation', (tester) async {
    await pumpApp(tester);
    await loginWithEmail(tester);

    await tester.tap(find.byKey(const ValueKey('account_tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account_logout_tile')));
    await tester.pumpAndSettle();

    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account_page')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('account_logout_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm_logout_button')));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('deleting the account returns to login with a notice', (
    tester,
  ) async {
    await pumpApp(tester);
    await loginWithEmail(tester);

    await tester.tap(find.byKey(const ValueKey('account_tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account_delete_button')));
    await tester.pumpAndSettle();

    expect(find.text('Eliminar tu cuenta es permanente'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('confirm_delete_account_button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Eliminar tu cuenta es permanente'), findsNothing);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Tu cuenta fue eliminada.'), findsOneWidget);
  });
}

class _RecordingAuthRepository extends FakeAuthRepository {
  const _RecordingAuthRepository() : super(artificialDelay: Duration.zero);

  @override
  Future<AuthSession?> loginWithGoogle({required String idToken}) async {
    final session = await super.loginWithGoogle(idToken: idToken);
    if (session == null) return null;
    return AuthSession(
      user: session.user,
      accessToken: session.accessToken,
      isNewUser: true,
    );
  }
}

class _FakeGoogleIdentityClient implements GoogleIdentityClient {
  _FakeGoogleIdentityClient({required this.isConfigured});

  @override
  final bool isConfigured;

  @override
  Future<String?> requestIdToken() async => 'google-id-token';

  @override
  Future<void> signOut() async {}

  @override
  Future<void> disconnect() async {}
}

class _NoopRegistrar implements NotificationDeviceRegistrar {
  @override
  Future<void> registerForSession(String accessToken) async {}

  @override
  Future<void> unregisterForSession(String accessToken) async {}

  @override
  void clearLocalSession() {}
}
