import 'package:firebase_messaging/firebase_messaging.dart';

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

  final receivedAt = (message.sentTime ?? DateTime.now()).toLocal();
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

  return AppNotification(
    id:
        explicitId ??
        '${receivedAt.microsecondsSinceEpoch}_${copy.title.hashCode}_${copy.body.hashCode}',
    title: copy.title,
    body: copy.body,
    receivedAt: receivedAt,
    source: source,
  );
}

String? _readText(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}
