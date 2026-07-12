import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/widgets/app_bottom_action_bar.dart';
import 'package:y4pido_app/core/widgets/app_pill.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('shared surfaces use the $brightness color scheme', (
      tester,
    ) async {
      final colorScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFFE53935),
        brightness: brightness,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true, colorScheme: colorScheme),
          home: Scaffold(
            body: const Center(
              child: AppIconLabelPill(
                icon: Icons.storefront_rounded,
                label: 'Comercio',
              ),
            ),
            bottomNavigationBar: const AppBottomActionBar(
              leading: Text('Total'),
              trailing: Text('Continuar'),
            ),
          ),
        ),
      );

      final bottomBarMaterial = tester.widget<Material>(
        find.descendant(
          of: find.byType(AppBottomActionBar),
          matching: find.byType(Material),
        ),
      );
      final pillText = tester.widget<Text>(find.text('Comercio'));
      final pillIcon = tester.widget<Icon>(
        find.byIcon(Icons.storefront_rounded),
      );

      expect(bottomBarMaterial.color, colorScheme.surface);
      expect(pillText.style?.color, colorScheme.onSurfaceVariant);
      expect(pillIcon.color, colorScheme.onSurfaceVariant);
    });
  }
}
