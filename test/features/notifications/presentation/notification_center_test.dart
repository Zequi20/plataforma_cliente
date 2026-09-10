import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/notifications/data/remote_message_notification_mapper.dart';
import 'package:y4pido_app/features/notifications/domain/entities/app_notification.dart';
import 'package:y4pido_app/features/notifications/presentation/pages/notifications_page.dart';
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

  test(
    'uses friendly copy when a courier is assigned to the customer order',
    () {
      final notification = appNotificationFromRemoteMessage(
        RemoteMessage(
          data: const <String, dynamic>{
            'template': 'order.assigned.customer',
            'status': 'ASSIGNED',
          },
          notification: const RemoteNotification(
            title: 'Pedido en camino',
            body: 'Tu pedido fue asignado a un repartidor.',
          ),
        ),
      );

      expect(notification, isNotNull);
      expect(notification!.title, '¡Tu pedido ya tiene repartidor!');
      expect(
        notification.body,
        'Un repartidor fue asignado y pronto pasará a retirarlo.',
      );
    },
  );

  test('maps an estimated delivery notification with its order context', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        messageId: 'estimated-delivery-1',
        data: <String, dynamic>{
          'template': 'order.estimated_delivery_updated.customer',
          'orderId': '101',
          'previousEstimatedDeliveryAt': '2026-09-10T18:00:00.000Z',
          'estimatedDeliveryAt': '2026-09-10T18:30:00.000Z',
        },
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.id, 'estimated-delivery-1');
    expect(notification.orderId, '101');
    expect(
      notification.previousEstimatedDeliveryAt,
      DateTime.utc(2026, 9, 10, 18),
    );
    expect(notification.estimatedDeliveryAt, DateTime.utc(2026, 9, 10, 18, 30));
    expect(notification.title, 'Cambió la hora estimada');
    expect(
      notification.body,
      'La hora estimada de tu pedido fue actualizada. Toca para ver los detalles.',
    );

    final readNotification = notification.copyWith(isRead: true);
    expect(readNotification.isRead, isTrue);
    expect(readNotification.orderId, '101');
    expect(
      readNotification.estimatedDeliveryAt,
      notification.estimatedDeliveryAt,
    );
  });

  test('accepts snake case order data and normalizes empty identifiers', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        data: <String, dynamic>{
          'template': 'order.estimated_delivery_updated.customer',
          'order_id': '  ',
          'previous_estimated_delivery_at': '2026-09-10T18:00:00.000Z',
          'estimated_delivery_at': '2026-09-10T18:45:00.000Z',
        },
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.orderId, isNull);
    expect(notification.estimatedDeliveryAt, DateTime.utc(2026, 9, 10, 18, 45));
  });

  test('replaces technical status changes with useful customer updates', () {
    const expectedCopies = <String, (String, String)>{
      'CONFIRMED': (
        '¡Tu pedido fue confirmado!',
        'Estamos buscando un repartidor disponible. Te avisaremos cuando alguien acepte la entrega.',
      ),
      'PICKED_UP': (
        '¡Tu pedido está en camino!',
        'El repartidor ya lo retiró y va hacia la dirección de entrega.',
      ),
      'DELIVERED': (
        '¡Pedido entregado!',
        'Tu pedido llegó a destino. ¡Que lo disfrutes!',
      ),
      'CANCELED': (
        'Tu pedido fue cancelado',
        'Este pedido ya no seguirá en curso. Revisa el detalle para más información.',
      ),
    };

    for (final entry in expectedCopies.entries) {
      final notification = appNotificationFromRemoteMessage(
        RemoteMessage(
          data: <String, dynamic>{
            'template': 'order.status_changed',
            'status': entry.key,
            'fulfillmentType': 'DELIVERY',
          },
          notification: RemoteNotification(
            title: 'Pedido ${entry.key.toLowerCase()}',
            body: 'El pedido cambió de estado: ASSIGNED → ${entry.key}',
          ),
        ),
      );

      expect(notification, isNotNull);
      expect(notification!.title, entry.value.$1);
      expect(notification.body, entry.value.$2);
    }
  });

  test('never exposes an unknown backend status to the customer', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        data: <String, dynamic>{
          'template': 'order.status_changed',
          'status': 'WAITING_FOR_DRONE',
        },
        notification: RemoteNotification(
          title: 'Status: WAITING_FOR_DRONE',
          body: 'Order status changed to WAITING_FOR_DRONE',
        ),
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.title, 'Hay novedades sobre tu pedido');
    expect(
      notification.body,
      'Tu pedido recibió una actualización. Revisa el detalle para obtener más información.',
    );
    expect(
      '${notification.title} ${notification.body}',
      isNot(contains('WAITING_FOR_DRONE')),
    );
  });

  test('uses pickup wording when a local order is completed', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        data: <String, dynamic>{
          'template': 'order.status_changed',
          'status': 'DELIVERED',
          'fulfillment_type': 'PICKUP',
        },
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.title, '¡Pedido retirado!');
    expect(
      notification.body,
      'Tu pedido fue retirado correctamente en el local.',
    );
  });

  test('accepts PICK_UP as a local-order modality variant', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        data: <String, dynamic>{
          'template': 'order.status_changed',
          'status': 'DELIVERED',
          'fulfillment_type': 'PICK_UP',
        },
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.title, '¡Pedido retirado!');
    expect(
      '${notification.title} ${notification.body}',
      isNot(contains('PICK_UP')),
    );
  });

  test('uses neutral wording when completion type is unavailable', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        data: <String, dynamic>{
          'template': 'order.status_changed',
          'status': 'DELIVERED',
        },
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.title, '¡Pedido completado!');
    expect(notification.body, 'Tu pedido se completó correctamente.');
  });

  test('filters technical copy even without a structured status field', () {
    const technicalMessages = <(String, String)>[
      ('Tu pedido cambió a PICK_UP', 'Estado actualizado: PICK_UP'),
      ('Order Update', 'Order status changed to IN_TRANSIT'),
      ('ORDER_ACCEPTED', 'Status: ORDER_ACCEPTED'),
      ('Pickup ready', 'Your pickup order is ready'),
      ('Checkout completed', 'Delivery order completed'),
    ];

    for (final copy in technicalMessages) {
      final notification = appNotificationFromRemoteMessage(
        RemoteMessage(
          data: const <String, dynamic>{'template': 'order.updated'},
          notification: RemoteNotification(title: copy.$1, body: copy.$2),
        ),
      );

      expect(notification, isNotNull);
      expect(notification!.title, 'Hay novedades sobre tu pedido');
      expect(
        notification.body,
        'Tu pedido recibió una actualización. Revisa el detalle para obtener más información.',
      );
    }
  });

  test('formats a confirmed price as part of the friendly message', () {
    final notification = appNotificationFromRemoteMessage(
      RemoteMessage(
        data: const <String, dynamic>{
          'template': 'order.price_confirmed.customer',
          'total': '350000',
          'currency': 'PYG',
        },
        notification: const RemoteNotification(
          title: 'Precio confirmado',
          body: 'El precio final de tu pedido es 350000 PYG.',
        ),
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.title, '¡El precio está confirmado!');
    expect(
      notification.body,
      'El total de tu pedido es ₲ 350.000. Ya puedes verlo en el detalle.',
    );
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

  testWidgets('empty notification center explains what will appear there', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: NotificationsPage())),
    );
    await tester.pump();

    expect(find.text('Todo al día'), findsOneWidget);
    expect(
      find.text('Cuando haya cambios en tus pedidos, te avisaremos por aquí.'),
      findsOneWidget,
    );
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
