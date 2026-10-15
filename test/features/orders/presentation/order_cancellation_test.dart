import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_tracking_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

void main() {
  Future<void> pumpTracking(
    WidgetTester tester,
    OrdersRepository repository,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [ordersRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: OrderTrackingPage(orderId: '4501')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder cancelButton() {
    return find.byKey(const ValueKey('tracking_cancel_order_button'));
  }

  // pumpAndSettle never returns once the order shows an infinite spinner
  // (for example "Buscando repartidor"), so advance the clock in steps.
  Future<void> pumpSteps(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> confirmCancellation(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      cancelButton(),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(cancelButton());
    await pumpSteps(tester);
    expect(find.text('¿Cancelar el pedido?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm_cancel_order_button')));
    await pumpSteps(tester);
  }

  testWidgets('a placed order can be canceled after confirming', (
    tester,
  ) async {
    final repository = FakeOrdersRepository(
      artificialDelay: Duration.zero,
      seededOrders: const <OrderDetail>[_placedOrder],
    );
    await pumpTracking(tester, repository);

    await confirmCancellation(tester);

    expect(cancelButton(), findsNothing);
    expect(find.text('El pedido fue cancelado.'), findsOneWidget);
    expect(find.text('Cancelaste el pedido.'), findsOneWidget);
  });

  testWidgets('the cancel button is hidden once the merchant confirms', (
    tester,
  ) async {
    await pumpTracking(
      tester,
      FakeOrdersRepository(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[
          OrderDetail(
            id: '4501',
            status: 'CONFIRMED',
            version: 3,
            merchantName: 'Pizza Norte',
            items: <OrderDetailItem>[],
          ),
        ],
      ),
    );
    await pumpSteps(tester);

    expect(find.text('Buscando repartidor'), findsWidgets);
    expect(cancelButton(), findsNothing);
  });

  testWidgets('a version conflict retries with the reloaded version', (
    tester,
  ) async {
    final repository = _StaleVersionOrdersRepository();
    await pumpTracking(tester, repository);

    await confirmCancellation(tester);

    expect(repository.cancelVersions, <int>[2, 3]);
    expect(find.text('El pedido fue cancelado.'), findsOneWidget);
  });

  testWidgets('a merchant confirmation in between explains the refusal', (
    tester,
  ) async {
    final repository = _ConfirmedMeanwhileOrdersRepository();
    await pumpTracking(tester, repository);

    await confirmCancellation(tester);

    expect(
      find.text(OrderCancellationException.notCancelableMessage),
      findsOneWidget,
    );
    expect(cancelButton(), findsNothing);
  });
}

const OrderDetail _placedOrder = OrderDetail(
  id: '4501',
  status: 'PLACED',
  version: 2,
  merchantName: 'Pizza Norte',
  items: <OrderDetailItem>[],
);

/// The screen holds version 2, but the backend already moved to version 3
/// while the order is still waiting for the merchant.
class _StaleVersionOrdersRepository extends FakeOrdersRepository {
  _StaleVersionOrdersRepository()
    : super(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[_placedOrder],
      );

  final List<int> cancelVersions = <int>[];
  bool _bumped = false;

  @override
  Future<OrderDetail> getOrderDetail({required String orderId}) async {
    final order = await super.getOrderDetail(orderId: orderId);
    if (!_bumped || order.version != 2) return order;
    return order.copyWith(version: 3);
  }

  @override
  Future<OrderDetail> cancelOrder({
    required String orderId,
    required int expectedVersion,
  }) async {
    cancelVersions.add(expectedVersion);
    if (!_bumped) {
      _bumped = true;
      throw const OrderCancellationException(
        OrderCancellationException.notCancelableMessage,
        failure: OrderCancellationFailure.versionConflict,
      );
    }
    final order = await super.getOrderDetail(orderId: orderId);
    return order.copyWith(status: 'CANCELED', version: expectedVersion + 1);
  }
}

class _ConfirmedMeanwhileOrdersRepository extends FakeOrdersRepository {
  _ConfirmedMeanwhileOrdersRepository()
    : super(
        artificialDelay: Duration.zero,
        seededOrders: const <OrderDetail>[_placedOrder],
      );

  bool _confirmed = false;

  @override
  Future<OrderDetail> getOrderDetail({required String orderId}) async {
    final order = await super.getOrderDetail(orderId: orderId);
    return _confirmed ? order.copyWith(status: 'CONFIRMED', version: 3) : order;
  }

  @override
  Future<OrderDetail> cancelOrder({
    required String orderId,
    required int expectedVersion,
  }) async {
    _confirmed = true;
    throw const OrderCancellationException(
      OrderCancellationException.notCancelableMessage,
      failure: OrderCancellationFailure.notCancelable,
    );
  }
}
