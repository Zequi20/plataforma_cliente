import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/domain/entities/operational_message.dart';
import 'package:y4pido_app/features/orders/presentation/widgets/operational_message_card.dart';
import 'package:y4pido_app/features/orders/presentation/widgets/operational_message_character_counter.dart';
import 'package:y4pido_app/features/orders/presentation/widgets/operational_message_selector.dart';

OperationalMessage _message({bool isRead = false}) {
  return OperationalMessage(
    id: '17',
    orderId: '123',
    senderId: '401',
    courierId: '501',
    type: OperationalMessageType.trafficDelay,
    text: 'Hay mucho tráfico, voy a demorarme.',
    createdAt: DateTime.utc(2026, 9, 11, 18),
    isRead: isRead,
  );
}

void main() {
  testWidgets('selector exposes predefined messages and reports selection', (
    tester,
  ) async {
    OperationalMessageType? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationalMessageSelector(
            selectedType: selected,
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('operational_message_type_OTHER')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('operational_message_type_TRAFFIC_DELAY')),
    );
    expect(selected, OperationalMessageType.trafficDelay);
  });

  testWidgets('character counter announces the limit and highlights overflow', (
    tester,
  ) async {
    final semanticsHandle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationalMessageCharacterCounter(
            text: List<String>.filled(301, 'x').join(),
          ),
        ),
      ),
    );

    expect(find.text('301/300'), findsOneWidget);
    final semantics = tester.getSemantics(
      find.byType(OperationalMessageCharacterCounter),
    );
    expect(semantics.label, contains('301 de 300 caracteres'));
    expect(semantics.value, 'Límite superado');
    semanticsHandle.dispose();
  });

  testWidgets('message card shows sent and unread indicators', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              OperationalMessageCard(
                message: _message(isRead: true),
                isOutgoing: true,
              ),
              OperationalMessageCard(message: _message(), isOutgoing: false),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Enviado'), findsOneWidget);
    expect(find.text('No leído'), findsOneWidget);
  });

  testWidgets('tapping an unread incoming card invokes the read callback', (
    tester,
  ) async {
    var markedAsRead = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationalMessageCard(
            message: _message(),
            isOutgoing: false,
            onMarkAsRead: () => markedAsRead = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(OperationalMessageCard));
    expect(markedAsRead, isTrue);
  });
}
