import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_focus_scroll_field.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_pill.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../../../../core/widgets/app_shimmer_placeholder.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/utils/business_datetime.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/estimated_delivery_formatter.dart';
import '../../../catalog/presentation/pages/commerce_page.dart';
import '../../../catalog/presentation/viewmodels/catalog_viewmodel.dart';
import '../../domain/entities/order_fulfillment_type.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/repositories/orders_repository.dart';
import '../utils/order_status_presenter.dart';
import '../realtime/order_realtime_update.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../widgets/order_status_chip.dart';
import 'order_tracking_page.dart';

class OrderHistoryPage extends ConsumerStatefulWidget {
  const OrderHistoryPage({super.key});

  @override
  ConsumerState<OrderHistoryPage> createState() => _OrderHistoryPageState();
}

class _OrderHistoryPageState extends ConsumerState<OrderHistoryPage> {
  late final TextEditingController _searchController;
  String _searchQuery = '';
  String? _reorderingOrderId;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController()..addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final nextQuery = _searchController.text;
    if (nextQuery == _searchQuery) return;
    setState(() {
      _searchQuery = nextQuery;
    });
  }

  List<OrderSummary> _filteredOrders(List<OrderSummary> orders) {
    final normalizedQuery = _normalizeSearchText(_searchQuery);
    if (normalizedQuery.isEmpty) return orders;

    final tokens = normalizedQuery
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);

    return <OrderSummary>[
      for (final order in orders)
        if (_matchesOrderQuery(
          order,
          normalizedQuery: normalizedQuery,
          tokens: tokens,
        ))
          order,
    ];
  }

  bool _matchesOrderQuery(
    OrderSummary order, {
    required String normalizedQuery,
    required List<String> tokens,
  }) {
    final haystack = _normalizeSearchText(
      '${_summaryTitle(order)} ${_summarySubtitle(order)} '
      '${OrderStatusPresenter.label(order.status, fulfillmentType: order.fulfillmentType, isService: order.isServiceOrder)} '
      '${order.id}',
    );
    if (haystack.contains(normalizedQuery)) return true;
    if (tokens.isEmpty) return false;
    for (final token in tokens) {
      if (!haystack.contains(token)) return false;
    }
    return true;
  }

  String _normalizeSearchText(String value) {
    var normalized = value.toLowerCase().trim();
    const replacements = <String, String>{
      'á': 'a',
      'à': 'a',
      'ä': 'a',
      'â': 'a',
      'é': 'e',
      'è': 'e',
      'ë': 'e',
      'ê': 'e',
      'í': 'i',
      'ì': 'i',
      'ï': 'i',
      'î': 'i',
      'ó': 'o',
      'ò': 'o',
      'ö': 'o',
      'ô': 'o',
      'ú': 'u',
      'ù': 'u',
      'ü': 'u',
      'û': 'u',
      'ñ': 'n',
    };

    replacements.forEach((from, to) {
      normalized = normalized.replaceAll(from, to);
    });
    return normalized.replaceAll(RegExp(r'\s+'), ' ');
  }

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersHistoryViewModelProvider);
    final realtimeUpdates = ref.watch(orderRealtimeUpdatesProvider);
    final trimmedQuery = _searchQuery.trim();
    final hasQuery = trimmedQuery.isNotEmpty;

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
            data: (historyState) {
              final orders = historyState.orders;
              if (orders.isEmpty) {
                return _buildMessageList(context, 'Aún no hay pedidos.');
              }

              final presentedOrders = <OrderSummary>[
                for (final order in orders)
                  orderSummaryWithRealtimeUpdate(
                    order,
                    realtimeUpdates[order.id],
                  ),
              ];
              final filteredOrders = _filteredOrders(presentedOrders);
              final showNoResults = hasQuery && filteredOrders.isEmpty;

              return ListView.separated(
                key: const ValueKey('orders_history_list'),
                padding: appKeyboardAwareScrollPadding(
                  context,
                  AppInsets.listPage,
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                // The footer loads older finished orders; active ones are
                // always loaded in full (H11).
                itemCount: showNoResults ? 2 : filteredOrders.length + 2,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  if (!showNoResults && index == filteredOrders.length + 1) {
                    return _HistoryFooter(
                      state: historyState,
                      onLoadMore: () => ref
                          .read(ordersHistoryViewModelProvider.notifier)
                          .loadMoreHistory(),
                    );
                  }
                  if (index == 0) {
                    return Card(
                      child: Padding(
                        padding: AppInsets.cardCompact,
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_outlined,
                              size: 20,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AppFocusScrollField(
                                child: TextField(
                                  key: const ValueKey(
                                    'order_history_search_input',
                                  ),
                                  controller: _searchController,
                                  textInputAction: TextInputAction.search,
                                  decoration: InputDecoration(
                                    hintText: 'Buscar por pedido o comercio',
                                    hintStyle: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                              ),
                            ),
                            if (hasQuery)
                              IconButton(
                                tooltip: 'Limpiar búsqueda',
                                visualDensity: VisualDensity.compact,
                                onPressed: _searchController.clear,
                                icon: const Icon(Icons.close_rounded),
                              ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (showNoResults) {
                    return Card(
                      child: Padding(
                        padding: AppInsets.cardCompact,
                        child: Text(
                          'No encontramos pedidos para "$trimmedQuery".',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    );
                  }

                  final order = filteredOrders[index - 1];
                  final isReordering = _reorderingOrderId == order.id;
                  final canReorder = !order.isCustom;
                  return Card(
                    child: InkWell(
                      key: ValueKey('order_history_item_${order.id}'),
                      borderRadius: BorderRadius.circular(AppRadii.medium),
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _OrderMerchantAvatar(
                                  imageUrls: <String?>[
                                    order.merchantImageUrl,
                                    ...order.productImageUrls,
                                  ],
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _summaryTitle(order),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Pedido #${order.id}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OrderStatusChip(
                                  status: order.status,
                                  fulfillmentType: order.fulfillmentType,
                                  isService: order.isServiceOrder,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // A canceled order keeps only the red status chip;
                            // the progress track would show it as packed.
                            if (OrderStatusPresenter.normalize(order.status) !=
                                'CANCELLED') ...[
                              _OrderProgressTrack(
                                status: order.status,
                                isService: order.isServiceOrder,
                              ),
                              const SizedBox(height: 12),
                            ],
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AppIconLabelPill(
                                  icon: _fulfillmentIcon(order),
                                  label: _modalityLabel(order),
                                ),
                                AppIconLabelPill(
                                  icon: order.isCustom
                                      ? Icons.edit_note_outlined
                                      : Icons.inventory_2_outlined,
                                  label: order.isCustom
                                      ? 'Pedido libre'
                                      : '${order.itemsCount} ${order.itemsCount == 1 ? 'ítem' : 'ítems'}',
                                ),
                                if (order.createdAt != null)
                                  AppIconLabelPill(
                                    icon: Icons.schedule_outlined,
                                    label: _formatCompactDate(order.createdAt!),
                                  ),
                                // Services have no ETA: the merchant
                                // agrees the time by phone.
                                if (order.estimatedDeliveryAt != null &&
                                    !order.isServiceOrder)
                                  AppIconLabelPill(
                                    icon: Icons.event_available_outlined,
                                    label:
                                        '${order.fulfillmentType.requiresAddress ? 'Entrega' : 'Disponible'}: ${formatEstimatedDeliveryAt(order.estimatedDeliveryAt!)}',
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Text(
                                  'Total',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const Spacer(),
                                Text(
                                  order.totalAmount == null
                                      ? (order.isCustom
                                            ? 'Pendiente de confirmación'
                                            : '-')
                                      : CurrencyFormatter.format(
                                          order.totalAmount!,
                                          order.currency,
                                        ),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: ValueKey(
                                  'order_history_reorder_${order.id}',
                                ),
                                onPressed:
                                    !canReorder || _reorderingOrderId != null
                                    ? null
                                    : () => _reorder(order),
                                icon: isReordering
                                    ? const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.replay_rounded),
                                label: Text(
                                  canReorder
                                      ? 'Pedir de nuevo'
                                      : 'Pedido libre',
                                ),
                              ),
                            ),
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

  Future<void> _reorder(OrderSummary order) async {
    if (_reorderingOrderId != null || order.isCustom) return;

    setState(() {
      _reorderingOrderId = order.id;
    });

    try {
      final detail = await ref.read(orderDetailProvider(order.id).future);
      final merchantId = detail.merchantId?.trim();
      if (merchantId == null || merchantId.isEmpty) {
        if (mounted) {
          AppToast.show(
            context,
            type: AppToastType.info,
            message: 'No pudimos identificar el comercio de este pedido.',
          );
        }
        return;
      }

      final initialQuantities = <String, int>{
        for (final item in detail.items)
          if (item.productId.trim().isNotEmpty && item.quantity > 0)
            item.productId: item.quantity,
      };
      if (initialQuantities.isEmpty) {
        if (mounted) {
          AppToast.show(
            context,
            type: AppToastType.info,
            message: 'Este pedido no tiene productos disponibles para repetir.',
          );
        }
        return;
      }

      final commerces = await ref.read(catalogViewModelProvider.future);
      CommercePage? commercePage;
      for (final commerce in commerces) {
        if (commerce.id == merchantId) {
          commercePage = CommercePage(
            commerce: commerce,
            initialQuantities: initialQuantities,
          );
          break;
        }
      }

      if (commercePage == null) {
        if (mounted) {
          AppToast.show(
            context,
            type: AppToastType.info,
            message:
                'Este comercio ya no está disponible para repetir el pedido.',
          );
        }
        return;
      }

      if (!mounted) return;
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute<void>(builder: (_) => commercePage!));
    } catch (_) {
      if (mounted) {
        AppToast.show(
          context,
          type: AppToastType.error,
          message: 'No pudimos preparar el pedido para repetirlo.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _reorderingOrderId = null;
        });
      }
    }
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
    if (order.isCustom) {
      final description = order.productDescription?.trim();
      return description == null || description.isEmpty
          ? 'Pedido libre'
          : description;
    }
    final merchantName = order.merchantName?.trim();
    if (merchantName != null && merchantName.isNotEmpty) {
      return merchantName;
    }
    return 'Pedido #${order.id}';
  }

  String _summarySubtitle(OrderSummary order) {
    final values = <String>['Pedido #${order.id}'];
    values.add(_modalityLabel(order));

    values.add(
      order.isCustom
          ? 'Pedido libre'
          : '${order.itemsCount} ${order.itemsCount == 1 ? 'ítem' : 'ítems'}',
    );

    final totalAmount = order.totalAmount;
    if (totalAmount != null) {
      values.add(CurrencyFormatter.format(totalAmount, order.currency));
    }

    final createdAt = order.createdAt;
    if (createdAt != null) {
      values.add(_formatDate(createdAt));
    }

    return values.join(' • ');
  }

  String _formatDate(DateTime date) {
    final d = toBusinessTime(date);
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final year = d.year.toString();
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  String _formatCompactDate(DateTime date) {
    final d = toBusinessTime(date);
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');
    return '$day/$month $hour:$minute';
  }

  // The summary has no address, so a service only reads as "Servicio".
  String _modalityLabel(OrderSummary order) =>
      order.isServiceOrder ? 'Servicio' : order.fulfillmentType.label;

  IconData _fulfillmentIcon(OrderSummary order) {
    if (order.isServiceOrder) return Icons.home_repair_service_outlined;
    return switch (order.fulfillmentType) {
      OrderFulfillmentType.delivery => Icons.delivery_dining_outlined,
      OrderFulfillmentType.pickup => Icons.storefront_outlined,
    };
  }
}

class _HistoryFooter extends StatelessWidget {
  const _HistoryFooter({required this.state, required this.onLoadMore});

  final OrdersHistoryState state;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final error = state.loadMoreError;
    if (!state.hasMoreHistory && error == null) {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (state.hasMoreHistory)
          OutlinedButton(
            key: const ValueKey('order_history_load_more'),
            onPressed: state.isLoadingMore ? null : onLoadMore,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: state.isLoadingMore
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Cargar pedidos anteriores'),
          ),
      ],
    );
  }
}

class _OrderMerchantAvatar extends StatefulWidget {
  const _OrderMerchantAvatar({required this.imageUrls});

  final List<String?> imageUrls;
  @override
  State<_OrderMerchantAvatar> createState() => _OrderMerchantAvatarState();
}

class _OrderProgressTrack extends StatelessWidget {
  const _OrderProgressTrack({required this.status, this.isService = false});

  final String status;
  final bool isService;

  int get _completedStep {
    if (isService) {
      return switch (OrderStatusPresenter.normalize(status)) {
        'DELIVERED' => 2,
        'PENDING' || 'CREATED' => 0,
        _ => 1,
      };
    }
    final normalized = status.trim().toUpperCase();
    if (normalized.contains('DELIVER') ||
        normalized.contains('COMPLET') ||
        normalized.contains('ENTREG')) {
      return 2;
    }
    if (normalized.contains('TRANSIT') ||
        normalized.contains('DISPATCH') ||
        normalized.contains('SHIPP') ||
        normalized.contains('CAMINO') ||
        normalized.contains('PREPAR')) {
      return 1;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final completedStep = _completedStep;
    final completedColor = completedStep == 2
        ? scheme.tertiary
        : scheme.primary;
    final labels = isService
        ? const <String>['Recibido', 'Confirmado', 'Realizado']
        : const <String>['Empaquetado', 'En camino', 'Entregado'];
    final icons = isService
        ? const <IconData>[
            Icons.inbox_outlined,
            Icons.event_available_outlined,
            Icons.check_box_outlined,
          ]
        : const <IconData>[
            Icons.inventory_2_outlined,
            Icons.delivery_dining_outlined,
            Icons.check_box_outlined,
          ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(AppRadii.medium),
        border: Border.all(color: scheme.secondary.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++) ...[
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icons[index],
                    size: 17,
                    color: index <= completedStep
                        ? completedColor
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    labels[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: index <= completedStep
                          ? completedColor
                          : scheme.onSurfaceVariant,
                      fontWeight: index <= completedStep
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (index < labels.length - 1)
              SizedBox(
                width: 22,
                child: Divider(
                  color: index < completedStep
                      ? completedColor
                      : scheme.outlineVariant,
                  thickness: 1.5,
                ),
              ),
          ],
        ],
      ),
    );
  }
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(Icons.storefront_outlined, color: scheme.primary),
    );
  }
}
