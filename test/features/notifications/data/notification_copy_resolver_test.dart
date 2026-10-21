import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/notifications/data/notification_copy_resolver.dart';

void main() {
  test('uses service copy when notify-svc marks a service order', () {
    final created = resolveFriendlyNotificationCopy(
      source: 'order.created.customer',
      data: const <String, dynamic>{
        'status': 'PLACED',
        'fulfillmentType': 'PICKUP',
        'serviceOrder': 'true',
      },
      fallbackTitle: '',
      fallbackBody: '',
    );
    final done = resolveFriendlyNotificationCopy(
      source: 'order.status_changed',
      data: const <String, dynamic>{
        'status': 'DELIVERED',
        'fulfillmentType': 'PICKUP',
        'serviceOrder': 'true',
      },
      fallbackTitle: '',
      fallbackBody: '',
    );

    expect(created.body, contains('coordinar el servicio'));
    expect(done.title, '¡Servicio realizado!');
  });

  test('keeps pickup copy for a pickup order of products', () {
    final done = resolveFriendlyNotificationCopy(
      source: 'order.status_changed',
      data: const <String, dynamic>{
        'status': 'DELIVERED',
        'fulfillmentType': 'PICKUP',
      },
      fallbackTitle: '',
      fallbackBody: '',
    );

    expect(done.title, '¡Pedido retirado!');
  });
}
