import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/app/y4pido_app.dart';
import 'package:y4pido_app/features/auth/data/repositories/fake_auth_repository.dart';
import 'package:y4pido_app/features/auth/presentation/viewmodels/auth_viewmodel.dart';
import 'package:y4pido_app/features/catalog/data/repositories/fake_catalog_repository.dart';
import 'package:y4pido_app/features/catalog/presentation/viewmodels/catalog_viewmodel.dart';
import 'package:y4pido_app/features/notifications/data/notification_device_service.dart';
import 'package:y4pido_app/features/notifications/data/remote_notification_interaction_source.dart';
import 'package:y4pido_app/features/notifications/domain/entities/app_notification.dart';
import 'package:y4pido_app/features/notifications/presentation/pages/notifications_page.dart';
import 'package:y4pido_app/features/notifications/presentation/viewmodels/notification_center_viewmodel.dart';
import 'package:y4pido_app/features/notifications/presentation/viewmodels/notification_navigation_viewmodel.dart';
import 'package:y4pido_app/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_detail.dart';
import 'package:y4pido_app/features/orders/presentation/pages/order_tracking_page.dart';
import 'package:y4pido_app/features/orders/presentation/viewmodels/orders_viewmodel.dart';

const _orderId = '4501';
const _estimatedDeliveryMessage = RemoteMessage(
  messageId: 'estimated-delivery-notification',
  data: <String, dynamic>{
    'template': 'order.estimated_delivery_updated.customer',
    'orderId': _orderId,
    'estimatedDeliveryAt': '2026-09-10T18:30:00.000Z',
  },
);
const _order = OrderDetail(
  id: _orderId,
  status: 'PLACED',
  version: 1,
  items: <OrderDetailItem>[],
);

void main() {
  test('navigation requests are consumed once per notification', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(notificationNavigationProvider.notifier);
    final notification = AppNotification(
      id: 'notification-1',
      title: 'Actualización',
      body: 'Cambió la hora estimada.',
      receivedAt: DateTime(2026, 9, 10),
      orderId: _orderId,
    );

    notifier.request(notification);
    expect(notifier.take(), notification);
    expect(container.read(notificationNavigationProvider), isNull);

    notifier.request(notification);
    expect(container.read(notificationNavigationProvider), isNull);

    notifier.clear();
    notifier.request(notification);
    expect(container.read(notificationNavigationProvider), notification);
  });

  testWidgets('tapping a notification in the complete list opens its order', (
    tester,
  ) async {
    final container = _notificationContainer();
    addTearDown(container.dispose);
    container
        .read(notificationCenterProvider.notifier)
        .add(
          AppNotification(
            id: 'list-notification',
            title: 'Cambió la hora estimada',
            body: 'Toca para ver los detalles.',
            receivedAt: DateTime.now(),
            orderId: _orderId,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('notification_item_list-notification')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OrderTrackingPage), findsOneWidget);
    expect(find.text('Pedido #$_orderId'), findsOneWidget);
  });

  testWidgets('tapping a notification in the preview opens its order', (
    tester,
  ) async {
    final container = _notificationContainer();
    addTearDown(container.dispose);
    container
        .read(notificationCenterProvider.notifier)
        .add(
          AppNotification(
            id: 'preview-notification',
            title: 'Cambió la hora estimada',
            body: 'Toca para ver los detalles.',
            receivedAt: DateTime.now(),
            orderId: _orderId,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: const <Widget>[NotificationBellButton()]),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open_notifications_button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const ValueKey('notification_preview_item_preview-notification'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OrderTrackingPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('notification_preview_list')),
      findsNothing,
    );
  });

  testWidgets('a cold-start notification opens after authentication', (
    tester,
  ) async {
    final interactions = StreamController<RemoteMessage>();
    final foreground = StreamController<RemoteMessage>();
    addTearDown(interactions.close);
    addTearDown(foreground.close);
    await _pumpApp(
      tester,
      interactions: interactions.stream,
      foreground: foreground.stream,
    );

    interactions.add(_estimatedDeliveryMessage);
    await tester.pump();
    expect(find.byType(OrderTrackingPage), findsNothing);

    await _login(tester);

    expect(find.byType(OrderTrackingPage), findsOneWidget);
    expect(find.text('Pedido #$_orderId'), findsOneWidget);
  });

  testWidgets('a background notification opens for an authenticated user', (
    tester,
  ) async {
    final interactions = StreamController<RemoteMessage>();
    final foreground = StreamController<RemoteMessage>();
    addTearDown(interactions.close);
    addTearDown(foreground.close);
    await _pumpApp(
      tester,
      interactions: interactions.stream,
      foreground: foreground.stream,
    );
    await _login(tester);

    interactions.add(_estimatedDeliveryMessage);
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(OrderTrackingPage), findsOneWidget);
    expect(find.text('Pedido #$_orderId'), findsOneWidget);
  });

  testWidgets('a foreground notification offers direct order navigation', (
    tester,
  ) async {
    final interactions = StreamController<RemoteMessage>();
    final foreground = StreamController<RemoteMessage>();
    addTearDown(interactions.close);
    addTearDown(foreground.close);
    await _pumpApp(
      tester,
      interactions: interactions.stream,
      foreground: foreground.stream,
    );
    await _login(tester);

    foreground.add(_estimatedDeliveryMessage);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AuthGate)),
    );
    expect(container.read(notificationCenterProvider), hasLength(1));
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.action?.label, 'Ver pedido');
    snackBar.action!.onPressed();
    await tester.pumpAndSettle();

    expect(find.byType(OrderTrackingPage), findsOneWidget);
  });
}

ProviderContainer _notificationContainer() {
  return ProviderContainer(
    overrides: <Override>[
      ordersRepositoryProvider.overrideWithValue(
        FakeOrdersRepository(
          artificialDelay: Duration.zero,
          seededOrders: const <OrderDetail>[_order],
        ),
      ),
    ],
  );
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required Stream<RemoteMessage> interactions,
  required Stream<RemoteMessage> foreground,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authRepositoryProvider.overrideWithValue(const FakeAuthRepository()),
        catalogRepositoryProvider.overrideWithValue(
          const FakeCatalogRepository(),
        ),
        ordersRepositoryProvider.overrideWithValue(
          FakeOrdersRepository(
            artificialDelay: Duration.zero,
            seededOrders: const <OrderDetail>[_order],
          ),
        ),
        notificationInteractionProvider.overrideWith((ref) => interactions),
        foregroundNotificationProvider.overrideWith((ref) => foreground),
      ],
      child: const Y4PidoApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _login(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    'user@example.com',
  );
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    '12345678',
  );
  await tester.tap(find.byKey(const ValueKey('login_button')));
  await tester.pumpAndSettle();
}
