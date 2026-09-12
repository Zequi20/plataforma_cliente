import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../viewmodels/operational_messages_viewmodel.dart';
import 'operational_message_card.dart';

class OperationalMessageHistoryCard extends ConsumerWidget {
  const OperationalMessageHistoryCard({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = operationalMessagesViewModelProvider(orderId);
    final asyncState = ref.watch(provider);
    final state = asyncState.valueOrNull;
    final notifier = ref.read(provider.notifier);
    final messages = state?.messages ?? const [];
    final unreadCount = messages.where((message) => !message.isRead).length;

    return Card(
      key: const ValueKey('operational_message_history_card'),
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mensajes del repartidor',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Historial del pedido · solo lectura',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (unreadCount > 0)
                  Semantics(
                    label: '$unreadCount mensajes no leídos',
                    child: Chip(
                      key: const ValueKey('operational_message_unread_badge'),
                      avatar: const Icon(
                        Icons.mark_unread_chat_alt_outlined,
                        size: 16,
                      ),
                      label: Text('$unreadCount'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (asyncState.isLoading && state == null)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: CircularProgressIndicator(
                    key: ValueKey('operational_message_history_loading'),
                  ),
                ),
              )
            else if (state?.loadStatus == OperationalMessagesLoadStatus.error)
              _HistoryError(
                message:
                    state?.failure?.message ??
                    'No pudimos cargar los mensajes.',
                onRetry: notifier.refresh,
              )
            else if (state?.isEmpty ?? true)
              const _HistoryEmpty()
            else ...[
              for (final message in messages)
                OperationalMessageCard(
                  key: ValueKey('operational_message_${message.id}'),
                  message: message,
                  isOutgoing: false,
                  onMarkAsRead: message.isRead
                      ? null
                      : () => notifier.markAsRead(message.id),
                ),
              if (state?.hasMore == true) ...[
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const ValueKey('operational_message_load_more'),
                    onPressed: state?.isLoadingMore == true
                        ? null
                        : notifier.loadMore,
                    child: state?.isLoadingMore == true
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Cargar mensajes anteriores'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  const _HistoryEmpty();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Este pedido todavía no tiene mensajes del repartidor',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Text(
          'Todavía no hay mensajes del repartidor para este pedido.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, key: const ValueKey('operational_message_history_error')),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          key: const ValueKey('operational_message_history_retry'),
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_outlined),
          label: const Text('Reintentar'),
        ),
      ],
    );
  }
}
