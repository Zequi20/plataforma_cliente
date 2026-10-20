import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_provider.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../application/order_submission_service.dart';
import '../../data/repositories/api_orders_repository.dart';
import '../../data/storage/order_attempt_store.dart';
import '../../domain/repositories/orders_repository.dart';

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  return ApiOrdersRepository(dio: ref.read(dioProvider));
});

final orderAttemptStoreProvider = Provider<OrderAttemptStore>((ref) {
  return SecureOrderAttemptStore();
});

final orderSubmissionServiceProvider = Provider<OrderSubmissionService>((ref) {
  return OrderSubmissionService(
    repository: ref.watch(ordersRepositoryProvider),
    store: ref.watch(orderAttemptStoreProvider),
  );
});

/// Stable identity of the signed-in account, used to scope pending order
/// attempts and lists. Never derived from the access token, so refreshing the
/// token keeps the same attempt. Null when nobody is signed in.
final currentOrderAccountIdProvider = Provider<String?>((ref) {
  final user = ref.watch(authViewModelProvider.select((state) => state.user));
  if (user == null) return null;
  final id = user.id?.trim();
  if (id != null && id.isNotEmpty) return 'user:$id';
  final customerId = user.customerId?.trim();
  if (customerId != null && customerId.isNotEmpty) {
    return 'customer:$customerId';
  }
  return 'email:${user.email.trim().toLowerCase()}';
});
