import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/notifications/data/remote_message_notification_mapper.dart';

void main() {
  test('maps an operational push to the order and message identifiers', () {
    final notification = appNotificationFromRemoteMessage(
      const RemoteMessage(
        messageId: 'push-1',
        data: <String, dynamic>{
          'template': 'order.operational_message.customer',
          'orderId': '4201',
          'messageId': '17',
          'body': 'Estoy llegando.',
        },
      ),
    );

    expect(notification, isNotNull);
    expect(notification!.orderId, '4201');
    expect(notification.messageId, '17');
    expect(isOperationalMessageNotification(notification), isTrue);
    expect(notification.title, 'Mensaje del repartidor');
  });

  test(
    'maps the Socket.IO operational push with the same stable id as FCM',
    () {
      final notification = appNotificationFromSocketPayload(<String, dynamic>{
        'template': 'order.operational_message.customer',
        'source': 'orders.order.operational_message_created',
        'data': <String, dynamic>{
          'orderId': '4201',
          'messageId': '17',
          'messageType': 'ARRIVING',
          'createdAt': '2026-09-12T15:00:00.000Z',
          'body': 'Estoy llegando.',
        },
      });

      expect(notification, isNotNull);
      expect(notification!.orderId, '4201');
      expect(notification.messageId, '17');
      expect(notification.id, 'operational_message:4201:17');
      expect(isOperationalMessageNotification(notification), isTrue);
    },
  );
}
