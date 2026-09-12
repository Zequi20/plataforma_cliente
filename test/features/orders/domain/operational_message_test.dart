import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/domain/entities/operational_message.dart';

void main() {
  test('exposes API values and localized copy for predefined messages', () {
    expect(OperationalMessageType.arriving.apiValue, 'ARRIVING');
    expect(
      OperationalMessageType.addressNotFound.label,
      'No encuentro la dirección.',
    );
    expect(
      OperationalMessageType.trafficDelay.predefinedText,
      'Hay mucho tráfico, voy a demorarme.',
    );
    expect(OperationalMessageType.other.requiresText, isTrue);
    expect(OperationalMessageType.other.predefinedText, isNull);
    expect(
      operationalMessageTypeFromApi('delivery_issue'),
      OperationalMessageType.deliveryIssue,
    );
  });

  test('maps message DTOs with numeric IDs and keeps read state', () {
    final message = OperationalMessage.fromJson(<String, dynamic>{
      'id': 17,
      'orderId': 123,
      'senderId': 401,
      'courierId': 501,
      'type': 'TRAFFIC_DELAY',
      'text': 'Hay mucho tráfico, voy a demorarme.',
      'createdAt': '2026-09-11T18:00:00Z',
      'isRead': true,
    });

    expect(message.id, '17');
    expect(message.orderId, '123');
    expect(message.type, OperationalMessageType.trafficDelay);
    expect(message.isRead, isTrue);
    expect(message.toJson()['type'], 'TRAFFIC_DELAY');
  });

  test('parses paginated history and detects the next page', () {
    final page = OperationalMessagePage.fromJson(<String, dynamic>{
      'data': <Object?>[
        <String, dynamic>{
          'id': 1,
          'orderId': 123,
          'senderId': 401,
          'courierId': 501,
          'type': 'ARRIVING',
          'text': 'Estoy llegando.',
          'createdAt': '2026-09-11T18:00:00Z',
        },
      ],
      'cursor': 1,
    });

    expect(page.messages.single.text, 'Estoy llegando.');
    expect(page.nextCursor, '1');
    expect(page.hasMore, isTrue);
  });

  test('rejects malformed payloads instead of creating partial models', () {
    expect(
      () => OperationalMessage.fromJson(<String, dynamic>{
        'id': 1,
        'orderId': 123,
        'senderId': 401,
        'courierId': 501,
        'type': 'UNKNOWN',
        'text': 'Mensaje',
        'createdAt': '2026-09-11T18:00:00Z',
      }),
      throwsFormatException,
    );
  });
}
