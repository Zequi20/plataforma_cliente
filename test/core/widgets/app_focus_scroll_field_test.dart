import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/widgets/app_focus_scroll_field.dart';

void main() {
  testWidgets('input surface omits its shadow inside a card', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Card(
            child: AppInputSurface(child: SizedBox(width: 100, height: 40)),
          ),
        ),
      ),
    );

    final decoratedBox = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(AppInputSurface),
        matching: find.byType(DecoratedBox),
      ),
    );
    final decoration = decoratedBox.decoration as BoxDecoration;

    expect(decoration.boxShadow, isEmpty);
  });

  testWidgets('input surface keeps its shadow outside a card', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppInputSurface(child: SizedBox(width: 100, height: 40)),
        ),
      ),
    );

    final decoratedBox = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(AppInputSurface),
        matching: find.byType(DecoratedBox),
      ),
    );
    final decoration = decoratedBox.decoration as BoxDecoration;

    expect(decoration.boxShadow, hasLength(1));
  });

  testWidgets('moves a focused trailing field to the top', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
          child: child!,
        ),
        home: const _FocusScrollHarness(),
      ),
    );
    await tester.pumpAndSettle();

    final scrollView = find.byKey(const ValueKey('focus_scroll_view'));
    final trailingField = find.byKey(const ValueKey('trailing_field'));
    await tester.ensureVisible(trailingField);
    await tester.pumpAndSettle();
    await tester.tap(trailingField);
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(trailingField).dy,
      closeTo(tester.getTopLeft(scrollView).dy, 1),
    );
  });
}

class _FocusScrollHarness extends StatelessWidget {
  const _FocusScrollHarness();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        key: const ValueKey('focus_scroll_view'),
        padding: appKeyboardAwareScrollPadding(
          context,
          const EdgeInsets.all(20),
        ),
        child: const Column(
          children: [
            AppFocusScrollField(child: TextField()),
            SizedBox(height: 900),
            AppFocusScrollField(
              child: TextField(key: ValueKey('trailing_field')),
            ),
          ],
        ),
      ),
    );
  }
}
