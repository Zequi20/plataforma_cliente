import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/app/y4pido_app.dart';
import 'package:y4pido_app/core/utils/currency_formatter.dart';
import 'package:y4pido_app/features/auth/data/repositories/fake_auth_repository.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/catalog/data/repositories/fake_catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';

void main() {
  testWidgets('Login -> Home -> Commerce products flow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
          catalogRepositoryProvider.overrideWithValue(
            const FakeCatalogRepository(),
          ),
        ],
        child: const Y4PidoApp(),
      ),
    );

    expect(find.text('Iniciar sesión'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('login_password')),
      '1234',
    );
    await tester.tap(find.byKey(const ValueKey('login_button')));

    await tester.pumpAndSettle();

    expect(find.text('Comercios'), findsOneWidget);
    expect(find.text('La Pizzería'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('commerce_c_pizza')));
    await tester.pumpAndSettle();

    expect(find.text('Pizza Margarita'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('add_product_p_marg')));
    await tester.pumpAndSettle();

    expect(find.text('1 producto seleccionado'), findsOneWidget);
    expect(
      find.text('Total: ${CurrencyFormatter.formatGuarani(24.9)}'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('place_order_button')));
    await tester.pumpAndSettle();

    expect(find.text('Confirmar pedido'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm_order_button')));
    await tester.pumpAndSettle();

    expect(find.text('Pedido enviado (simulado).'), findsOneWidget);
    expect(find.byKey(const ValueKey('place_order_button')), findsNothing);
  });
}
