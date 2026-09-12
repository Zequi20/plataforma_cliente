import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/operational_message.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/operational_messages_viewmodel.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';
import 'package:y4pido_app/features/orders/presentation/widgets/operational_message_history_card.dart';

const _order = OrderDetail(
  id: 'order-history-1',
  status: 'ASSIGNED',
  items: <OrderDetailItem>[],
);
const _orderId = 'order-history-1';

OperationalMessage _message(String id, String text, DateTime createdAt) {
  return OperationalMessage(
    id: id,
    orderId: _order.id,
    senderId: '91',
    courierId: '7',
    type: OperationalMessageType.other,
    text: text,
    createdAt: createdAt,
  );
}

void main() {
  testWidgets('shows an explicit empty read-only history', (tester) async {
    final repository = FakeOrdersRepository(
      artificialDelay: Duration.zero,
      seededOrders: const <OrderDetail>[_order],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('operational_message_history_card')),
      findsOneWidget,
    );
    expect(find.text('Historial del pedido · solo lectura'), findsOneWidget);
    expect(
      find.text('Todavía no hay mensajes del repartidor para este pedido.'),
      findsOneWidget,
    );
  });

  testWidgets('orders messages chronologically and marks an unread message', (
    tester,
  ) async {
    final repository = FakeOrdersRepository(
      artificialDelay: Duration.zero,
      seededOrders: const <OrderDetail>[_order],
      seededOperationalMessages: <String, List<OperationalMessage>>{
        _order.id: <OperationalMessage>[
          _message('2', 'Segundo aviso', DateTime.utc(2026, 9, 12, 12)),
          _message('1', 'Primer aviso', DateTime.utc(2026, 9, 12, 11)),
        ],
      },
    );
    final container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: OperationalMessageHistoryCard(orderId: _orderId),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final first = tester.getTopLeft(find.text('Primer aviso')).dy;
    final second = tester.getTopLeft(find.text('Segundo aviso')).dy;
    expect(first, lessThan(second));
    expect(
      find.byKey(const ValueKey('operational_message_unread_badge')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('operational_message_1')));
    await tester.pump();
    final state = container
        .read(operationalMessagesViewModelProvider(_order.id))
        .value!;
    expect(state.messages.first.isRead, isTrue);
  });
}

Widget _app(FakeOrdersRepository repository) {
  return ProviderScope(
    overrides: [ordersRepositoryProvider.overrideWithValue(repository)],
    child: const MaterialApp(
      home: Scaffold(body: OperationalMessageHistoryCard(orderId: _orderId)),
    ),
  );
}
