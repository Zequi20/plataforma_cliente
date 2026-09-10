import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/widgets/app_gradient_surface.dart';
import '../../../../core/widgets/app_scrollable_state.dart';
import '../navigation/notification_navigation.dart';
import '../viewmodels/notification_center_viewmodel.dart';
import '../widgets/notification_list_item.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(notificationCenterProvider.notifier).markAllAsRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final notifications = ref.watch(notificationCenterProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: AppGradientSurface(
        child: notifications.isEmpty
            ? const AppScrollableState(child: _EmptyNotifications())
            : ListView.separated(
                key: const ValueKey('notifications_list'),
                padding: AppInsets.listPage,
                itemCount: notifications.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final notification = notifications[index];
                  return Card(
                    key: ValueKey('notification_item_${notification.id}'),
                    child: NotificationListItem(
                      notification: notification,
                      onTap: notificationOrderId(notification) == null
                          ? null
                          : () {
                              ref
                                  .read(notificationCenterProvider.notifier)
                                  .markAsRead(<String>[notification.id]);
                              openNotificationOrder(context, notification);
                            },
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: AppInsets.messageHorizontal,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.notifications_none_rounded,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Todo al día', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Cuando haya cambios en tus pedidos, te avisaremos por aquí.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
