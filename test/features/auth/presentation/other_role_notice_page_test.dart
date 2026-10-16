import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/auth/domain/entities/app_role.dart';
import 'package:y4pido_app/features/auth/presentation/pages/other_role_notice_page.dart';

void main() {
  testWidgets('courier sessions are sent to the courier app', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: OtherRoleNoticePage(role: AppRole.courier)),
      ),
    );

    expect(find.text('Esta app es para clientes'), findsOneWidget);
    expect(find.textContaining('app de repartidores'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('other_role_logout_button')),
      findsOneWidget,
    );
  });
}
