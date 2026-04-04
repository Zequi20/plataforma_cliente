import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/repositories/orders_repository.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../widgets/order_status_chip.dart';
import 'order_tracking_page.dart';

class OrderHistoryPage extends ConsumerWidget {
  const OrderHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersState = ref.watch(ordersHistoryViewModelProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pedidos')),
      body: AppGradientSurface(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(ordersHistoryViewModelProvider.notifier).refresh(),
          child: ordersState.when(
            loading: _buildLoadingList,
            error: (error, _) => _buildMessageList(
              context,
              _resolveOrderHistoryErrorMessage(error),
            ),
            data: (orders) {
              if (orders.isEmpty) {
                return _buildMessageList(context, 'Aún no hay pedidos.');
              }

              return ListView.separated(
                key: const ValueKey('orders_history_list'),
                padding: AppInsets.listPage,
                itemCount: orders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final order = orders[index];
                  return Card(
                    child: InkWell(
                      key: ValueKey('order_history_item_${order.id}'),
                      borderRadius: BorderRadius.circular(24),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                OrderTrackingPage(orderId: order.id),
                          ),
                        );
                      },
                      child: Padding(
                        padding: AppInsets.cardCompact,
                        child: Row(
                          children: [
                            _OrderMerchantAvatar(
                              imageUrl: order.merchantImageUrl,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _summaryTitle(order),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(_summarySubtitle(order)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            OrderStatusChip(status: order.status),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  String _resolveOrderHistoryErrorMessage(Object error) {
    if (error is OrderHistoryException) {
      final message = error.message.trim();
      if (message.isNotEmpty) return message;
    }
    return 'No se pudo cargar el historial de pedidos.';
  }

  Widget _buildLoadingList() {
    return const AppScrollableState(
      topSpacing: 96,
      child: CircularProgressIndicator(),
    );
  }

  Widget _buildMessageList(BuildContext context, String message) {
    return AppScrollableState(
      topSpacing: 96,
      child: Text(message, style: Theme.of(context).textTheme.bodyLarge),
    );
  }

  String _summaryTitle(OrderSummary order) {
    final merchantName = order.merchantName?.trim();
    if (merchantName != null && merchantName.isNotEmpty) {
      return merchantName;
    }
    return 'Pedido #${order.id}';
  }

  String _summarySubtitle(OrderSummary order) {
    final values = <String>['Pedido #${order.id}'];

    values.add('${order.itemsCount} item${order.itemsCount == 1 ? '' : 's'}');

    final totalAmount = order.totalAmount;
    if (totalAmount != null) {
      values.add(CurrencyFormatter.formatGuarani(totalAmount));
    }

    final createdAt = order.createdAt;
    if (createdAt != null) {
      values.add(_formatDate(createdAt));
    }

    return values.join(' • ');
  }

  String _formatDate(DateTime date) {
    final d = date.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final year = d.year.toString();
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }
}

class _OrderMerchantAvatar extends StatelessWidget {
  const _OrderMerchantAvatar({this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final trimmedImageUrl = imageUrl?.trim();
    if (trimmedImageUrl == null || trimmedImageUrl.isEmpty) {
      return const _OrderMerchantAvatarFallback();
    }

    return SizedBox(
      width: 44,
      height: 44,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          trimmedImageUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _OrderMerchantAvatarFallback(),
        ),
      ),
    );
  }
}

class _OrderMerchantAvatarFallback extends StatelessWidget {
  const _OrderMerchantAvatarFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFFFEAE8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.storefront_rounded, color: Color(0xFFFF3B30)),
    );
  }
}
