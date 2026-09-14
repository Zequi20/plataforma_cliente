import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/business_datetime.dart';
import '../../domain/entities/operational_message.dart';
import 'operational_message_status_indicator.dart';

class OperationalMessageCard extends StatelessWidget {
  const OperationalMessageCard({
    super.key,
    required this.message,
    required this.isOutgoing,
    this.isRead,
    this.onMarkAsRead,
  });

  final OperationalMessage message;
  final bool isOutgoing;
  final bool? isRead;
  final VoidCallback? onMarkAsRead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final resolvedIsRead = isRead ?? message.isRead;
    final isUnread = !isOutgoing && !resolvedIsRead;

    return Semantics(
      label: _semanticsLabel(),
      button: isUnread && onMarkAsRead != null,
      child: Card(
        color: isOutgoing ? scheme.primaryContainer : scheme.surface,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.card),
          onTap: isUnread ? onMarkAsRead : null,
          child: Padding(
            padding: AppInsets.cardCompact,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MessageAvatar(isOutgoing: isOutgoing),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              message.typeLabel,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          OperationalMessageStatusIndicator(
                            isOutgoing: isOutgoing,
                            isRead: resolvedIsRead,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        message.text,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: isOutgoing
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        formatOperationalMessageTimestamp(message.createdAt),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _semanticsLabel() {
    final direction = isOutgoing ? 'Mensaje enviado' : 'Mensaje recibido';
    final resolvedIsRead = isRead ?? message.isRead;
    final unread = !isOutgoing && !resolvedIsRead ? ' No leído.' : '';
    return '$direction. ${message.typeLabel}. ${message.text}.$unread';
  }
}

class _MessageAvatar extends StatelessWidget {
  const _MessageAvatar({required this.isOutgoing});

  final bool isOutgoing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: isOutgoing ? scheme.primary : scheme.secondaryContainer,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(
        isOutgoing ? Icons.delivery_dining_outlined : Icons.chat_bubble_outline,
        size: 21,
        color: isOutgoing ? scheme.onPrimary : scheme.onSecondaryContainer,
      ),
    );
  }
}

String formatOperationalMessageTimestamp(DateTime timestamp) {
  return DateFormat('dd/MM · HH:mm').format(toBusinessTime(timestamp));
}
