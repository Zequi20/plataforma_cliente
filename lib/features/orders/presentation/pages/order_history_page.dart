import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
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
                              imageUrls: <String?>[order.merchantImageUrl],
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

class _OrderMerchantAvatar extends StatefulWidget {
  const _OrderMerchantAvatar({required this.imageUrls});

  final List<String?> imageUrls;
  @override
  State<_OrderMerchantAvatar> createState() => _OrderMerchantAvatarState();
}

class _OrderMerchantAvatarState extends State<_OrderMerchantAvatar> {
  late List<String> _candidates;
  int _candidateIndex = 0;
  bool _isSwitchingCandidate = false;
  bool _showShimmer = true;
  bool _didScheduleShimmerHide = false;

  @override
  void initState() {
    super.initState();
    _candidates = _normalizeImageUrls(widget.imageUrls);
  }

  @override
  void didUpdateWidget(covariant _OrderMerchantAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextCandidates = _normalizeImageUrls(widget.imageUrls);
    if (_sameUrls(_candidates, nextCandidates)) return;

    _candidates = nextCandidates;
    _candidateIndex = 0;
    _isSwitchingCandidate = false;
    _showShimmer = true;
    _didScheduleShimmerHide = false;
  }

  List<String> _normalizeImageUrls(List<String?> values) {
    final normalizedUrls = <String>[];
    final seen = <String>{};

    for (final value in values) {
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) continue;
      if (!seen.add(trimmed)) continue;
      normalizedUrls.add(trimmed);
    }

    return normalizedUrls;
  }

  bool _sameUrls(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _advanceToNextCandidate() {
    if (_isSwitchingCandidate) return;
    if (_candidateIndex >= _candidates.length - 1) return;

    _isSwitchingCandidate = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _candidateIndex += 1;
        _isSwitchingCandidate = false;
        _showShimmer = true;
        _didScheduleShimmerHide = false;
      });
    });
  }

  void _scheduleShimmerHide({Duration delay = Duration.zero}) {
    if (_didScheduleShimmerHide) return;
    _didScheduleShimmerHide = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(delay, () {
        if (!mounted || !_showShimmer) return;
        setState(() {
          _showShimmer = false;
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_candidates.isEmpty) {
      return const _OrderMerchantAvatarFallback();
    }

    final imageUrl = _candidates[_candidateIndex];
    return SizedBox(
      width: 44,
      height: 44,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              imageUrl,
              key: ValueKey<String>(imageUrl),
              fit: BoxFit.cover,
              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded || frame != null) {
                  _scheduleShimmerHide(
                    delay: wasSynchronouslyLoaded
                        ? Duration.zero
                        : const Duration(milliseconds: 120),
                  );
                  return child;
                }
                return const SizedBox.shrink();
              },
              errorBuilder: (_, error, _) {
                debugPrint(
                  'OrderHistory merchant image load failed for "$imageUrl": $error',
                );
                if (_candidateIndex >= _candidates.length - 1) {
                  _scheduleShimmerHide();
                }
                _advanceToNextCandidate();
                return const _OrderMerchantAvatarFallback();
              },
            ),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _showShimmer ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: const AppShimmerPlaceholder(
                  width: 44,
                  height: 44,
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                ),
              ),
            ),
          ],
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
