import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/config/app_env.dart';
import '../../auth/domain/entities/app_role.dart';
import '../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../presentation/viewmodels/notification_center_viewmodel.dart';
import '../../orders/presentation/viewmodels/operational_messages_viewmodel.dart';
import 'remote_message_notification_mapper.dart';

final notificationsRealtimeServiceProvider =
    Provider<NotificationsRealtimeService>((ref) {
      final service = NotificationsRealtimeService(ref);
      ref.onDispose(service.dispose);
      return service;
    });

final notificationsRealtimeBootstrapProvider = Provider<void>((ref) {
  final service = ref.watch(notificationsRealtimeServiceProvider);

  ref.listen<AuthState>(authViewModelProvider, (previous, next) {
    final token = next.accessToken?.trim();
    if (token == null || token.isEmpty || next.user?.role != AppRole.customer) {
      service.disconnect();
      return;
    }
    service.connect(token: token);
  }, fireImmediately: true);
});

class NotificationsRealtimeService {
  NotificationsRealtimeService(this._ref);

  final Ref _ref;
  io.Socket? _socket;
  String? _currentToken;
  bool _isDisposed = false;

  void connect({required String token}) {
    if (_isDisposed) return;

    final normalizedToken = token.trim();
    if (normalizedToken.isEmpty) {
      disconnect();
      return;
    }

    // The notify gateway authenticates the Socket.IO handshake and routes the
    // connection to the JWT subject's private room. Do not create a socket for
    // an incomplete/opaque token (for example while a session is restoring).
    final userId = _userIdFromAccessToken(normalizedToken);
    if (userId == null) {
      disconnect();
      return;
    }

    if (_socket != null && _currentToken == normalizedToken) {
      if (!(_socket!.connected)) _socket!.connect();
      return;
    }

    _closeSocket();
    _currentToken = normalizedToken;
    final bearerToken = normalizedToken.startsWith('Bearer ')
        ? normalizedToken
        : 'Bearer $normalizedToken';
    final socket = io.io(AppEnv.notifySocketBaseUrl, <String, dynamic>{
      'path': AppEnv.notifySocketPath,
      'transports': <String>['websocket'],
      'autoConnect': false,
      'auth': <String, String>{'token': bearerToken},
      'extraHeaders': <String, String>{'Authorization': bearerToken},
      'query': <String, String>{'token': bearerToken},
      'reconnection': true,
      'reconnectionDelay': 1000,
      'reconnectionDelayMax': 8000,
      'forceNew': true,
    });

    socket.onConnect((_) {
      _debugLog('connected: ${socket.id}');
      socket.emitWithAck(
        'notifications.join',
        <String, String>{'userId': userId},
        ack: (dynamic payload) {
          if (payload is Map && payload['ok'] != true) {
            _debugLog('notifications.join rejected: ${payload['error']}');
          }
        },
      );
    });
    socket.on('notifications.push', _handleNotification);
    socket.on('connect_error', (error) {
      _debugLog('connect_error: $error');
    });
    socket.on('error', (error) {
      _debugLog('error: $error');
    });
    socket.onDisconnect((_) => _debugLog('disconnected'));

    _socket = socket;
    socket.connect();
  }

  void disconnect() {
    _currentToken = null;
    _closeSocket();
  }

  void dispose() {
    _isDisposed = true;
    _closeSocket();
  }

  void _handleNotification(dynamic payload) {
    if (_isDisposed) return;
    final notification = appNotificationFromSocketPayload(payload);
    if (notification == null) return;

    _ref.read(notificationCenterProvider.notifier).add(notification);
    final orderId = notification.orderId?.trim();
    if (isOperationalMessageNotification(notification) &&
        orderId != null &&
        orderId.isNotEmpty) {
      _ref.invalidate(operationalMessagesViewModelProvider(orderId));
    }
  }

  void _closeSocket() {
    final socket = _socket;
    _socket = null;
    if (socket == null) return;
    socket.disconnect();
    socket.dispose();
  }

  String? _userIdFromAccessToken(String accessToken) {
    final token = accessToken.replaceFirst(
      RegExp(r'^Bearer\s+', caseSensitive: false),
      '',
    );
    final segments = token.split('.');
    if (segments.length < 2) return null;

    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(segments[1]))),
      );
      if (payload is! Map) return null;
      final userId = payload['sub']?.toString().trim();
      return userId == null || userId.isEmpty ? null : userId;
    } catch (_) {
      return null;
    }
  }

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('NotificationsRealtimeService -> $message');
  }
}
