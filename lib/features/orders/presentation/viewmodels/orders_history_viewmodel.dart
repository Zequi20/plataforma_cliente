import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_list_page.dart';
import '../../domain/entities/order_summary.dart';
import 'orders_viewmodel.dart';

final ordersHistoryViewModelProvider =
    AsyncNotifierProvider<OrdersHistoryViewModel, OrdersHistoryState>(
      OrdersHistoryViewModel.new,
    );

final orderDetailProvider = FutureProvider.family<OrderDetail, String>((
  ref,
  orderId,
) async {
  // A different account must never reuse another account's cached detail.
  ref.watch(currentOrderAccountIdProvider);
  final repository = ref.read(ordersRepositoryProvider);
  return repository.getOrderDetail(orderId: orderId);
});

/// Customer orders split as the API publishes them (H11): every active order
/// (all pages) and the loaded part of the history.
@immutable
class OrdersHistoryState {
  const OrdersHistoryState({
    required this.active,
    required this.history,
    this.historyCursor,
    this.hasMoreHistory = false,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  final List<OrderSummary> active;
  final List<OrderSummary> history;
  final String? historyCursor;
  final bool hasMoreHistory;
  final bool isLoadingMore;
  final String? loadMoreError;

  /// Active first, then history; an order appears once even if it changed
  /// status between the two requests.
  List<OrderSummary> get orders {
    final seen = <String>{};
    return <OrderSummary>[
      for (final order in <OrderSummary>[...active, ...history])
        if (seen.add(order.id)) order,
    ];
  }

  OrdersHistoryState copyWith({
    List<OrderSummary>? history,
    String? historyCursor,
    bool? hasMoreHistory,
    bool? isLoadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return OrdersHistoryState(
      active: active,
      history: history ?? this.history,
      historyCursor: historyCursor ?? this.historyCursor,
      hasMoreHistory: hasMoreHistory ?? this.hasMoreHistory,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class OrdersHistoryViewModel extends AsyncNotifier<OrdersHistoryState> {
  static const int pageSize = 20;

  /// Guards against an endless cursor chain from a misbehaving server.
  static const int maxActivePages = 20;

  @override
  Future<OrdersHistoryState> build() async {
    // Rebuilding on account change drops every page of the previous account.
    ref.watch(currentOrderAccountIdProvider);
    return _loadFirstPages();
  }

  Future<void> refresh() async {
    state = const AsyncLoading<OrdersHistoryState>();
    state = await AsyncValue.guard(_loadFirstPages);
  }

  Future<void> loadMoreHistory() async {
    final current = state.valueOrNull;
    if (current == null ||
        current.isLoadingMore ||
        !current.hasMoreHistory ||
        current.historyCursor == null) {
      return;
    }
    final accountId = ref.read(currentOrderAccountIdProvider);
    state = AsyncData(
      current.copyWith(isLoadingMore: true, clearLoadMoreError: true),
    );
    try {
      final page = await ref
          .read(ordersRepositoryProvider)
          .listOrdersPage(
            scope: OrderListScope.history,
            cursor: current.historyCursor,
            limit: pageSize,
          );
      // The account changed while the page was loading: drop the result.
      if (ref.read(currentOrderAccountIdProvider) != accountId) return;
      final latest = state.valueOrNull ?? current;
      final known = <String>{for (final order in latest.orders) order.id};
      state = AsyncData(
        latest.copyWith(
          history: <OrderSummary>[
            ...latest.history,
            for (final order in page.orders)
              if (!known.contains(order.id)) order,
          ],
          historyCursor: page.nextCursor,
          hasMoreHistory: page.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      final latest = state.valueOrNull ?? current;
      state = AsyncData(
        latest.copyWith(
          isLoadingMore: false,
          loadMoreError: 'No pudimos cargar más pedidos. Intenta nuevamente.',
        ),
      );
    }
  }

  Future<OrdersHistoryState> _loadFirstPages() async {
    final repository = ref.read(ordersRepositoryProvider);
    final results = await Future.wait<Object>([
      _loadAllActive(),
      repository.listOrdersPage(scope: OrderListScope.history, limit: pageSize),
    ]);
    final active = results[0] as List<OrderSummary>;
    final historyPage = results[1] as OrderListPage;
    final activeIds = <String>{for (final order in active) order.id};
    return OrdersHistoryState(
      active: active,
      history: <OrderSummary>[
        for (final order in historyPage.orders)
          if (!activeIds.contains(order.id)) order,
      ],
      historyCursor: historyPage.nextCursor,
      hasMoreHistory: historyPage.hasMore,
    );
  }

  Future<List<OrderSummary>> _loadAllActive() async {
    final repository = ref.read(ordersRepositoryProvider);
    final orders = <OrderSummary>[];
    final seen = <String>{};
    String? cursor;
    var pages = 0;
    do {
      final page = await repository.listOrdersPage(
        scope: OrderListScope.active,
        cursor: cursor,
        limit: pageSize,
      );
      for (final order in page.orders) {
        if (seen.add(order.id)) orders.add(order);
      }
      cursor = page.hasMore ? page.nextCursor : null;
      pages += 1;
    } while (cursor != null && pages < maxActivePages);
    return orders;
  }
}
