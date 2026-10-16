import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'remote_message_notification_mapper.dart';
import 'firebase_bootstrap.dart';

/// Receives FCM data messages when the Flutter UI isolate is not running.
///
/// This must remain a top-level entry point: Android invokes it from a
/// background isolate and release builds can otherwise tree-shake it away.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  final firebaseReady = await initializeFirebaseSafely();
  if (!firebaseReady) return;

  try {
    await NotificationPresentationService.initialize();

    // Android displays notification payloads itself while the app is in the
    // background. Only data messages need a local notification here; showing
    // both would result in duplicate entries in the notification shade.
    if (message.notification == null) {
      await NotificationPresentationService.show(message);
    }
  } catch (error, stackTrace) {
    debugPrint(
      'Unable to present a background notification: $error\n$stackTrace',
    );
  }
}

/// Owns the native notification channel and the local notification fallback
/// used for data-only FCM messages.
abstract final class NotificationPresentationService {
  static const String _channelId = 'order_updates';
  static const String _channelName = 'Actualizaciones de pedidos';
  static const String _channelDescription =
      'Mensajes del repartidor y cambios importantes de tus pedidos.';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static final StreamController<RemoteMessage> _interactionsController =
      StreamController<RemoteMessage>.broadcast();

  static Future<void>? _initialization;
  static bool _initialized = false;

  static Stream<RemoteMessage> get interactions =>
      _interactionsController.stream;

  static Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initialization ??= _initialize();
  }

  static Future<void> _initialize() async {
    try {
      if (kIsWeb ||
          (defaultTargetPlatform != TargetPlatform.android &&
              defaultTargetPlatform != TargetPlatform.iOS &&
              defaultTargetPlatform != TargetPlatform.macOS)) {
        _initialized = true;
        return;
      }

      const initializationSettings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      await _plugin.initialize(
        settings: initializationSettings,
        onDidReceiveNotificationResponse: _handleNotificationResponse,
      );

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.createNotificationChannel(
              const AndroidNotificationChannel(
                _channelId,
                _channelName,
                description: _channelDescription,
                importance: Importance.high,
              ),
            );
      }

      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          );
      _initialized = true;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  static Future<void> show(RemoteMessage message) async {
    if (!_initialized) await initialize();

    final notification = appNotificationFromRemoteMessage(message);
    if (notification == null || kIsWeb) return;

    final details = NotificationDetails(
      android: defaultTargetPlatform == TargetPlatform.android
          ? const AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: _channelDescription,
              importance: Importance.high,
              priority: Priority.high,
              icon: 'ic_stat_notification',
            )
          : null,
      iOS: defaultTargetPlatform == TargetPlatform.iOS
          ? const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            )
          : null,
      macOS: defaultTargetPlatform == TargetPlatform.macOS
          ? const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            )
          : null,
    );

    await _plugin.show(
      id: notification.id.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: details,
      payload: jsonEncode(message.toMap()),
    );
  }

  static Future<RemoteMessage?> initialInteraction() async {
    if (!_initialized) await initialize();
    if (kIsWeb) return null;

    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    return _messageFromPayload(details?.notificationResponse?.payload);
  }

  static void _handleNotificationResponse(NotificationResponse response) {
    final message = _messageFromPayload(response.payload);
    if (message != null) _interactionsController.add(message);
  }

  static RemoteMessage? _messageFromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return null;
      return RemoteMessage.fromMap(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }
}
