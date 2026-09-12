import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/operational_message.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/operational_messages_viewmodel.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

void main() {
  const order = OrderDetail(
    id: '123',
    status: 'ASSIGNED',
    items: <OrderDetailItem>[],
  );
  final seededMessage = OperationalMessage(
    id: '1',
    orderId: '123',
    senderId: '401',
    courierId: '501',
    type: OperationalMessageType.arriving,
    text: 'Estoy llegando.',
    createdAt: DateTime.utc(2026, 9, 11, 18),
  );

  ProviderContainer createContainer(FakeOrdersRepository repository) {
    final container = ProviderContainer(
      overrides: [ordersRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'represents the empty history explicitly after a successful load',
    () async {
      final repository = FakeOrdersRepository(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[order],
      );
      final container = createContainer(repository);

      final state = await container.read(
        operationalMessagesViewModelProvider('123').future,
      );

      expect(state.loadStatus, OperationalMessagesLoadStatus.empty);
      expect(state.isEmpty, isTrue);
      expect(state.messages, isEmpty);
    },
  );

  test(
    'loads history, marks incoming messages as read and reports send success',
    () async {
      final repository = FakeOrdersRepository(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[order],
        seededOperationalMessages: <String, List<OperationalMessage>>{
          '123': <OperationalMessage>[seededMessage],
        },
      );
      final container = createContainer(repository);
      final provider = operationalMessagesViewModelProvider('123');
      await container.read(provider.future);
      final notifier = container.read(provider.notifier);

      expect(
        container.read(provider).value?.loadStatus,
        OperationalMessagesLoadStatus.loaded,
      );
      notifier.markAsRead('1');
      expect(container.read(provider).value?.messages.single.isRead, isTrue);

      await notifier.send(
        type: OperationalMessageType.other,
        text: 'Estoy en la entrada lateral.',
      );
      final state = container.read(provider).value!;
      expect(state.sendStatus, OperationalMessageSendStatus.success);
      expect(state.messages, hasLength(2));
      expect(state.messages.last.text, 'Estoy en la entrada lateral.');
    },
  );

  test(
    'keeps a typed failure when sending is rejected by order state',
    () async {
      final repository = FakeOrdersRepository(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[
          OrderDetail(
            id: '123',
            status: 'DELIVERED',
            items: <OrderDetailItem>[],
          ),
        ],
      );
      final container = createContainer(repository);
      final provider = operationalMessagesViewModelProvider('123');
      await container.read(provider.future);

      await container
          .read(provider.notifier)
          .send(type: OperationalMessageType.arriving);
      final state = container.read(provider).value!;
      expect(state.sendStatus, OperationalMessageSendStatus.error);
      expect(
        state.failure?.failure,
        OperationalMessageFailure.orderStateConflict,
      );
      expect(state.failure?.message, contains('ya no permite'));
    },
  );

  test(
    'maps a load failure to the error state without exposing technical details',
    () async {
      final repository = FakeOrdersRepository(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[],
      );
      final container = createContainer(repository);

      final state = await container.read(
        operationalMessagesViewModelProvider('missing').future,
      );

      expect(state.loadStatus, OperationalMessagesLoadStatus.error);
      expect(state.failure?.failure, OperationalMessageFailure.notFound);
      expect(state.failure?.message, 'No se encontró el pedido solicitado.');
    },
  );
}
