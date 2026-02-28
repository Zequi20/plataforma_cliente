import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_summary.dart';
import 'orders_viewmodel.dart';

final ordersHistoryViewModelProvider =
    AsyncNotifierProvider<OrdersHistoryViewModel, List<OrderSummary>>(
      OrdersHistoryViewModel.new,
    );

final orderDetailProvider = FutureProvider.family<OrderDetail, String>((
  ref,
  orderId,
) async {
  final repository = ref.read(ordersRepositoryProvider);
  return repository.getOrderDetail(orderId: orderId);
});

class OrdersHistoryViewModel extends AsyncNotifier<List<OrderSummary>> {
  @override
  Future<List<OrderSummary>> build() async {
    final repository = ref.read(ordersRepositoryProvider);
    return repository.listOrders();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repository = ref.read(ordersRepositoryProvider);
      return repository.listOrders();
    });
  }
}
