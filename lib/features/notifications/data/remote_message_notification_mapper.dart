import 'package:firebase_messaging/firebase_messaging.dart';

import '../../../core/utils/api_datetime.dart';
import '../domain/entities/app_notification.dart';
import 'notification_copy_resolver.dart';

AppNotification? appNotificationFromRemoteMessage(RemoteMessage message) {
  final title =
      _readText(message.notification?.title) ??
      _readText(message.data['title']);
  final body =
      _readText(message.notification?.body) ?? _readText(message.data['body']);

  final source =
      _readText(message.data['template']) ??
      _readText(message.data['source']) ??
      _readText(message.data['type']);
  final hasStatus = <String>[
    'status',
    'toStatus',
    'to_status',
    'orderStatus',
    'order_status',
  ].any((key) => _readText(message.data[key]) != null);
  if (title == null && body == null && source == null && !hasStatus) {
    return null;
  }

  final receivedAt = (message.sentTime ?? DateTime.now()).toUtc();
  final explicitId =
      _readText(message.messageId) ??
      _readText(message.data['notificationId']) ??
      _readText(message.data['notification_id']) ??
      _readText(message.data['id']);
  final copy = resolveFriendlyNotificationCopy(
    source: source,
    data: message.data,
    fallbackTitle: title ?? 'Tienes una novedad',
    fallbackBody: body ?? '',
  );
  final orderId =
      _readText(message.data['orderId']) ?? _readText(message.data['order_id']);
  final messageId =
      _readText(message.data['messageId']) ??
      _readText(message.data['message_id']);
  final previousEstimatedDeliveryAt = _readDateTime(
    message.data['previousEstimatedDeliveryAt'] ??
        message.data['previous_estimated_delivery_at'],
  );
  final estimatedDeliveryAt = _readDateTime(
    message.data['estimatedDeliveryAt'] ??
        message.data['estimated_delivery_at'],
  );

  return AppNotification(
    id: _notificationId(
      explicitId: explicitId,
      receivedAt: receivedAt,
      title: copy.title,
      body: copy.body,
      source: source,
      orderId: orderId,
      messageId: messageId,
    ),
    title: copy.title,
    body: copy.body,
    receivedAt: receivedAt,
    source: source,
    orderId: orderId,
    messageId: messageId,
    previousEstimatedDeliveryAt: previousEstimatedDeliveryAt,
    estimatedDeliveryAt: estimatedDeliveryAt,
  );
}

/// Maps the payload emitted by notify-svc over Socket.IO.
///
/// Socket and FCM carry the same operational message. A stable id is used so
/// receiving both transports does not duplicate the notification in the
/// center or the unread badge.
AppNotification? appNotificationFromSocketPayload(Object? payload) {
  final root = _asMap(payload);
  if (root == null) return null;

  final nestedData = _asMap(root['data']) ?? const <String, dynamic>{};
  final data = <String, dynamic>{
    ...nestedData,
    if (root['template'] != null) 'template': root['template'],
    if (root['source'] != null) 'source': root['source'],
    if (root['title'] != null) 'title': root['title'],
    if (root['body'] != null) 'body': root['body'],
  };
  final source =
      _readText(root['template']) ??
      _readText(root['source']) ??
      _readText(data['template']) ??
      _readText(data['source']);
  final title = _readText(root['title']) ?? _readText(data['title']);
  final body = _readText(root['body']) ?? _readText(data['body']);
  final orderId = _readText(data['orderId']) ?? _readText(data['order_id']);
  final messageId =
      _readText(data['messageId']) ?? _readText(data['message_id']);
  final receivedAt =
      _readDateTime(data['createdAt'] ?? data['created_at']) ??
      DateTime.now().toUtc();
  if (title == null && body == null && source == null) return null;

  final copy = resolveFriendlyNotificationCopy(
    source: source,
    data: data,
    fallbackTitle: title ?? 'Tienes una novedad',
    fallbackBody: body ?? '',
  );
  return AppNotification(
    id: _notificationId(
      explicitId:
          _readText(data['notificationId']) ??
          _readText(data['notification_id']),
      receivedAt: receivedAt,
      title: copy.title,
      body: copy.body,
      source: source,
      orderId: orderId,
      messageId: messageId,
    ),
    title: copy.title,
    body: copy.body,
    receivedAt: receivedAt,
    source: source,
    orderId: orderId,
    messageId: messageId,
  );
}

bool isOperationalMessageNotification(AppNotification notification) {
  final source = notification.source?.trim().toLowerCase() ?? '';
  return source == 'order.operational_message.customer' ||
      source == 'orders.order.operational_message_created';
}

DateTime? _readDateTime(Object? value) {
  final text = _readText(value);
  return parseApiInstant(text);
}

String _notificationId({
  required String? explicitId,
  required DateTime receivedAt,
  required String title,
  required String body,
  required String? source,
  required String? orderId,
  required String? messageId,
}) {
  if (isOperationalMessageNotification(
        AppNotification(
          id: '',
          title: title,
          body: body,
          receivedAt: receivedAt,
          source: source,
          orderId: orderId,
          messageId: messageId,
        ),
      ) &&
      orderId != null &&
      messageId != null) {
    return 'operational_message:$orderId:$messageId';
  }
  return explicitId ??
      '${receivedAt.microsecondsSinceEpoch}_${title.hashCode}_${body.hashCode}';
}

String? _readText(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, dynamic item) => MapEntry(key.toString(), item));
  }
  return null;
}
