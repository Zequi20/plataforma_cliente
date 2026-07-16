import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/notifications/data/remote_message_notification_mapper.dart';
import 'package:y4pido_app/features/notifications/domain/entities/app_notification.dart';
import 'package:y4pido_app/features/notifications/presentation/viewmodels/notification_center_viewmodel.dart';
import 'package:y4pido_app/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:y4pido_app/features/notifications/presentation/widgets/notification_list_item.dart';

void main() {
  test('maps an FCM message into an app notification', () {
    final sentAt = DateTime.utc(2026, 7, 15, 12, 30);
    final notification = appNotificationFromRemoteMessage(
      RemoteMessage(
        messageId: 'notification-1',
        sentTime: sentAt,
        data: const <String, dynamic>{'template': 'order.updated'},
        notification: const RemoteNotification(
          title: 'Pedido actualizado',
          body: 'Tu pedido está en camino.',
        ),
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.id, 'notification-1');
    expect(notification.title, 'Pedido actualizado');
    expect(notification.body, 'Tu pedido está en camino.');
    expect(notification.source, 'order.updated');
    expect(notification.isRead, isFalse);
  });

  test('notification center keeps newest first and avoids duplicate IDs', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(notificationCenterProvider.notifier);
    final now = DateTime(2026, 7, 15, 12);

    notifier.add(
      AppNotification(
        id: 'old',
        title: 'Anterior',
        body: 'Primera versión',
        receivedAt: now.subtract(const Duration(hours: 1)),
      ),
    );
    notifier.add(
      AppNotification(
        id: 'new',
        title: 'Reciente',
        body: 'La más reciente',
        receivedAt: now,
      ),
    );
    notifier.add(
      AppNotification(
        id: 'old',
        title: 'Anterior actualizada',
        body: 'No debe duplicarse',
        receivedAt: now.subtract(const Duration(minutes: 30)),
      ),
    );

    final notifications = container.read(notificationCenterProvider);
    expect(notifications, hasLength(2));
    expect(notifications.map((item) => item.id), <String>['new', 'old']);
    expect(notifications.last.title, 'Anterior actualizada');

    notifier.markAllAsRead();
    expect(
      container.read(notificationCenterProvider).every((item) => item.isRead),
      isTrue,
    );
  });

  testWidgets('bell previews five notifications and opens the complete list', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(notificationCenterProvider.notifier);
    final now = DateTime.now();

    for (var index = 0; index < 7; index++) {
      notifier.add(
        AppNotification(
          id: 'n$index',
          title: 'Notificación ${index + 1}',
          body: 'Detalle ${index + 1}',
          receivedAt: now.subtract(Duration(minutes: index)),
        ),
      );
    }

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: const [NotificationBellButton()]),
          ),
        ),
      ),
    );

    expect(find.text('7'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('open_notifications_button')));
    await tester.pumpAndSettle();

    final previewList = tester.widget<ListView>(
      find.byKey(const ValueKey('notification_preview_list')),
    );
    final previewDelegate =
        previewList.childrenDelegate as SliverChildBuilderDelegate;
    expect(
      previewDelegate.childCount,
      NotificationBellButton.previewLimit * 2 - 1,
    );
    expect(find.text('Notificación 1'), findsOneWidget);
    expect(find.text('Notificación 6'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('view_all_notifications_button')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('notifications_list')), findsOneWidget);
    final completeList = tester.widget<ListView>(
      find.byKey(const ValueKey('notifications_list')),
    );
    final completeDelegate =
        completeList.childrenDelegate as SliverChildBuilderDelegate;
    expect(completeDelegate.childCount, 13);
  });

  testWidgets('notification preview stays above the bottom system inset', (
    tester,
  ) async {
    const systemBottomInset = 40.0;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(bottom: systemBottomInset),
                viewPadding: const EdgeInsets.only(bottom: systemBottomInset),
              ),
              child: child!,
            );
          },
          home: Scaffold(
            appBar: AppBar(actions: const [NotificationBellButton()]),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open_notifications_button')));
    await tester.pumpAndSettle();

    final screenBottom = tester.getRect(find.byType(Scaffold)).bottom;
    final actionBottom = tester
        .getRect(find.byKey(const ValueKey('view_all_notifications_button')))
        .bottom;

    expect(actionBottom, lessThanOrEqualTo(screenBottom - systemBottomInset));
  });

  test('formats recent notification timestamps', () {
    final now = DateTime(2026, 7, 15, 12);

    expect(
      formatNotificationTimestamp(
        now.subtract(const Duration(seconds: 30)),
        now: now,
      ),
      'Ahora',
    );
    expect(
      formatNotificationTimestamp(
        now.subtract(const Duration(minutes: 12)),
        now: now,
      ),
      'Hace 12 min',
    );
    expect(
      formatNotificationTimestamp(
        now.subtract(const Duration(days: 2)),
        now: now,
      ),
      'Hace 2 d',
    );
  });
}
