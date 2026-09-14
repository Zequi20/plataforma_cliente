import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/business_datetime.dart';
import '../../domain/entities/app_notification.dart';

class NotificationListItem extends StatelessWidget {
  const NotificationListItem({
    super.key,
    required this.notification,
    this.compact = false,
    this.onTap,
  });

  final AppNotification notification;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Semantics(
      label: '${notification.title}. ${notification.body}',
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.small),
                ),
                alignment: Alignment.center,
                child: Icon(
                  _notificationIcon(notification.source),
                  size: 22,
                  color: scheme.onPrimaryContainer,
                ),
              ),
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
                            notification.title,
                            maxLines: compact ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (!notification.isRead) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Semantics(
                            label: 'No leída',
                            child: Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(top: 5),
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (notification.body.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        notification.body,
                        maxLines: compact ? 2 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      formatNotificationTimestamp(notification.receivedAt),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String formatNotificationTimestamp(DateTime receivedAt, {DateTime? now}) {
  final localReceivedAt = toBusinessTime(receivedAt);
  final localNow = toBusinessTime(now ?? DateTime.now());
  final difference = localNow.difference(localReceivedAt);

  if (difference.isNegative || difference.inMinutes < 1) return 'Ahora';
  if (difference.inMinutes < 60) return 'Hace ${difference.inMinutes} min';
  if (difference.inHours < 24) return 'Hace ${difference.inHours} h';
  if (difference.inDays < 7) return 'Hace ${difference.inDays} d';
  return DateFormat('dd/MM/yyyy · HH:mm').format(localReceivedAt);
}

IconData _notificationIcon(String? source) {
  final normalizedSource = source?.toLowerCase() ?? '';
  if (normalizedSource.contains('order') ||
      normalizedSource.contains('pedido')) {
    return Icons.receipt_long_outlined;
  }
  if (normalizedSource.contains('deliver') ||
      normalizedSource.contains('courier') ||
      normalizedSource.contains('repart')) {
    return Icons.delivery_dining_outlined;
  }
  return Icons.notifications_none_rounded;
}
