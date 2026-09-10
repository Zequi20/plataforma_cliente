import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../domain/entities/app_notification.dart';
import '../navigation/notification_navigation.dart';
import '../pages/notifications_page.dart';
import '../viewmodels/notification_center_viewmodel.dart';
import 'notification_list_item.dart';

class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  static const int previewLimit = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(
      notificationCenterProvider.select(
        (notifications) =>
            notifications.where((notification) => !notification.isRead).length,
      ),
    );

    return IconButton(
      key: const ValueKey('open_notifications_button'),
      tooltip: 'Notificaciones',
      onPressed: () => _showPreview(context, ref),
      icon: Badge(
        key: const ValueKey('notifications_badge'),
        isLabelVisible: unreadCount > 0,
        label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }

  Future<void> _showPreview(BuildContext context, WidgetRef ref) async {
    final visibleIds = ref
        .read(notificationCenterProvider)
        .take(previewLimit)
        .map((notification) => notification.id);
    ref.read(notificationCenterProvider.notifier).markAsRead(visibleIds);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return Consumer(
          builder: (context, ref, _) {
            final notifications = ref
                .watch(notificationCenterProvider)
                .take(previewLimit)
                .toList(growable: false);
            return _NotificationPreviewSheet(
              notifications: notifications,
              onClose: () => Navigator.of(sheetContext).pop(),
              onOpenNotification: (notification) {
                ref.read(notificationCenterProvider.notifier).markAsRead(
                  <String>[notification.id],
                );
                Navigator.of(sheetContext).pop();
                openNotificationOrder(context, notification);
              },
              onOpenAll: () {
                ref.read(notificationCenterProvider.notifier).markAllAsRead();
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsPage(),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _NotificationPreviewSheet extends StatelessWidget {
  const _NotificationPreviewSheet({
    required this.notifications,
    required this.onClose,
    required this.onOpenNotification,
    required this.onOpenAll,
  });

  final List<AppNotification> notifications;
  final VoidCallback onClose;
  final ValueChanged<AppNotification> onOpenNotification;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final desiredHeight = notifications.isEmpty
        ? 250.0
        : 150.0 + (notifications.length * 96);
    final height = desiredHeight.clamp(0.0, screenHeight * 0.78).toDouble();

    return SafeArea(
      top: false,
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Notificaciones',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Divider(color: scheme.outlineVariant),
            Expanded(
              child: notifications.isEmpty
                  ? Center(
                      child: Padding(
                        padding: AppInsets.messageHorizontal,
                        child: Text(
                          'Todo al día. Te avisaremos por aquí cuando haya novedades sobre tus pedidos.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      key: const ValueKey('notification_preview_list'),
                      itemCount: notifications.length,
                      separatorBuilder: (_, _) =>
                          Divider(indent: 76, color: scheme.outlineVariant),
                      itemBuilder: (context, index) {
                        final notification = notifications[index];
                        return NotificationListItem(
                          key: ValueKey(
                            'notification_preview_item_${notification.id}',
                          ),
                          notification: notification,
                          compact: true,
                          onTap: notificationOrderId(notification) == null
                              ? null
                              : () => onOpenNotification(notification),
                        );
                      },
                    ),
            ),
            Divider(color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
              child: SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  key: const ValueKey('view_all_notifications_button'),
                  onPressed: onOpenAll,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  iconAlignment: IconAlignment.end,
                  label: const Text('Ver todas las notificaciones'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
