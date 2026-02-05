import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/main.dart';

void main() {
  testWidgets('Login -> Home -> Commerce products flow',
      (WidgetTester tester) async {
    await tester.pumpWidget(const Y4PidoApp());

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
  });
}
