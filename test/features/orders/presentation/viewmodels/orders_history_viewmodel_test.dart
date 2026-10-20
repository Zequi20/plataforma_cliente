// H11: active orders are never hidden behind recent finished ones, pages do
// not repeat orders, and another account never sees the previous lists.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_list_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_history_viewmodel.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

OrderDetail _order(String id, String status, DateTime createdAt) => OrderDetail(
  id: id,
  status: status,
  version: 0,
  createdAt: createdAt,
  items: const <OrderDetailItem>[],
);

/// One old active order behind 45 newer delivered ones.
List<OrderDetail> _seed(String prefix) {
  final base = DateTime.utc(2026, 9, 1, 12);
  return <OrderDetail>[
    _order('${prefix}_active', 'PLACED', base),
    for (var index = 1; index <= 45; index++)
      _order(
        '${prefix}_done_$index',
        'DELIVERED',
        base.add(Duration(minutes: index)),
      ),
  ];
}

class _CountingOrders extends FakeOrdersRepository {
  _CountingOrders(List<OrderDetail> seeded)
    : super(artificialDelay: Duration.zero, seededOrders: seeded);

  final List<String> requests = <String>[];

  @override
  Future<OrderListPage> listOrdersPage({
    required OrderListScope scope,
    String? cursor,
    int limit = 20,
  }) {
    requests.add('${scope.apiValue}:${cursor ?? '-'}');
    return super.listOrdersPage(scope: scope, cursor: cursor, limit: limit);
  }
}

final _accountProvider = StateProvider<String?>((ref) => 'user:a');

void main() {
  test(
    'loads an old active order even with 45 newer delivered orders',
    () async {
      final orders = _CountingOrders(_seed('a'));
      final container = ProviderContainer(
        overrides: <Override>[
          ordersRepositoryProvider.overrideWithValue(orders),
          currentOrderAccountIdProvider.overrideWith(
            (ref) => ref.watch(_accountProvider),
          ),
        ],
      );
      addTearDown(container.dispose);

      final state = await container.read(ordersHistoryViewModelProvider.future);

      expect(state.active.map((order) => order.id), <String>['a_active']);
      expect(state.orders.first.id, 'a_active');
      expect(state.history, hasLength(20));
      expect(state.hasMoreHistory, isTrue);
    },
  );

  test('pages the history with the cursor without repeating orders', () async {
    final orders = _CountingOrders(_seed('a'));
    final container = ProviderContainer(
      overrides: <Override>[
        ordersRepositoryProvider.overrideWithValue(orders),
        currentOrderAccountIdProvider.overrideWith(
          (ref) => ref.watch(_accountProvider),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(ordersHistoryViewModelProvider.future);
    final notifier = container.read(ordersHistoryViewModelProvider.notifier);

    await notifier.loadMoreHistory();
    await notifier.loadMoreHistory();
    final state = container.read(ordersHistoryViewModelProvider).requireValue;

    final ids = state.orders.map((order) => order.id).toList();
    expect(ids, hasLength(46));
    expect(ids.toSet(), hasLength(46));
    expect(state.hasMoreHistory, isFalse);
    expect(
      orders.requests.where((request) => request.startsWith('history:')),
      hasLength(3),
    );
  });

  test('switching account drops the previous lists and cursors', () async {
    final orders = _CountingOrders(_seed('a'));
    final container = ProviderContainer(
      overrides: <Override>[
        ordersRepositoryProvider.overrideWithValue(orders),
        currentOrderAccountIdProvider.overrideWith(
          (ref) => ref.watch(_accountProvider),
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      ordersHistoryViewModelProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    await container.read(ordersHistoryViewModelProvider.future);
    await container
        .read(ordersHistoryViewModelProvider.notifier)
        .loadMoreHistory();
    orders.requests.clear();

    container.read(_accountProvider.notifier).state = 'user:b';
    final state = await container.read(ordersHistoryViewModelProvider.future);

    // A fresh first page for the new account: no cursor from the old one.
    expect(orders.requests, <String>['active:-', 'history:-']);
    expect(state.history, hasLength(20));
    expect(state.historyCursor, isNot(isNull));
  });
}
