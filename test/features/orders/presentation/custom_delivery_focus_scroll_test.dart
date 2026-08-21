import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/presentation/pages/custom_delivery_page.dart';

void main() {
  testWidgets('focused custom-order inputs scroll to the top', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
            child: child!,
          ),
          home: const CustomDeliveryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final formList = find.descendant(
      of: find.byType(Form),
      matching: find.byType(ListView),
    );
    final formScrollable = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          widget.axisDirection == AxisDirection.down &&
          widget.physics is AlwaysScrollableScrollPhysics,
    );
    expect(formList, findsOneWidget);
    expect(formScrollable, findsOneWidget);

    final firstField = find.byKey(const ValueKey('custom_origin_name'));
    await tester.tap(firstField);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(firstField).dy,
      closeTo(tester.getTopLeft(formList).dy, 1),
    );

    final lastField = find.byKey(const ValueKey('custom_notes'));
    for (
      var attempt = 0;
      attempt < 20 && lastField.evaluate().isEmpty;
      attempt++
    ) {
      await tester.dragFrom(
        tester.getTopLeft(formList) + const Offset(5, 180),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
    }

    expect(lastField, findsOneWidget);
    await tester.tap(lastField);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(lastField).dy,
      closeTo(tester.getTopLeft(formList).dy, 1),
    );
  });
}
