import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../../core/config/app_env.dart';
import '../../data/repositories/api_orders_repository.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';

final ordersRealtimeServiceProvider = Provider<OrdersRealtimeService>((ref) {
  final service = OrdersRealtimeService(ref);
  ref.onDispose(service.dispose);
  return service;
});

final ordersRealtimeBootstrapProvider = Provider<void>((ref) {
  final service = ref.watch(ordersRealtimeServiceProvider);
  final ordersRepository = ref.watch(ordersRepositoryProvider);

  if (ordersRepository is! ApiOrdersRepository) {
    service.disconnect();
    return;
  }

  ref.listen<String?>(
    authViewModelProvider.select((state) => state.accessToken),
    (previous, next) {
      final token = next?.trim();
      if (token == null || token.isEmpty) {
        service.disconnect();
        return;
      }
      service.connect(token: token);
    },
    fireImmediately: true,
  );
});

class OrdersRealtimeService {
  OrdersRealtimeService(this._ref);

  final Ref _ref;
  final Set<String> _joinedOrderIds = <String>{};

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

    if (_socket != null && _currentToken == normalizedToken) {
      if (!(_socket!.connected)) {
        _socket!.connect();
      }
      return;
    }

    _closeSocket(clearJoinedOrders: false);
    _currentToken = normalizedToken;

    final bearerToken = normalizedToken.startsWith('Bearer ')
        ? normalizedToken
        : 'Bearer $normalizedToken';

    final socket = io.io(AppEnv.ordersSocketBaseUrl, <String, dynamic>{
      'path': AppEnv.ordersSocketPath,
      'transports': <String>['websocket'],
      'autoConnect': false,
      'auth': <String, String>{'token': bearerToken},
      'extraHeaders': <String, String>{'Authorization': bearerToken},
      'query': <String, String>{'token': bearerToken},
      'reconnection': true,
      'reconnectionDelay': 1000,
      'reconnectionDelayMax': 8000,
    });

    _registerHandlers(socket);
    _socket = socket;
    socket.connect();
  }

  void watchOrder(String orderId) {
    final normalizedOrderId = orderId.trim();
    if (normalizedOrderId.isEmpty) return;

    final shouldJoin = _joinedOrderIds.add(normalizedOrderId);
    if (!shouldJoin) return;

    _emitOrderJoin(normalizedOrderId);
  }

  void unwatchOrder(String orderId) {
    final normalizedOrderId = orderId.trim();
    if (normalizedOrderId.isEmpty) return;

    final shouldLeave = _joinedOrderIds.remove(normalizedOrderId);
    if (!shouldLeave) return;

    _emitOrderLeave(normalizedOrderId);
  }

  void disconnect() {
    _currentToken = null;
    _closeSocket(clearJoinedOrders: true);
  }

  void dispose() {
    _isDisposed = true;
    _closeSocket(clearJoinedOrders: true);
  }

  void _closeSocket({required bool clearJoinedOrders}) {
    final socket = _socket;
    _socket = null;

    if (clearJoinedOrders) {
      _joinedOrderIds.clear();
    }

    if (socket == null) return;
    socket.disconnect();
    socket.dispose();
  }

  void _registerHandlers(io.Socket socket) {
    socket.onConnect((_) {
      _debugLog('connected: ${socket.id}');
      _invalidateOrdersHistory();
      _rejoinTrackedOrders();
    });

    socket.on('connect_error', (error) {
      _debugLog('connect_error: $error');
    });

    socket.on('error', (error) {
      _debugLog('error: $error');
    });

    socket.onDisconnect((_) {
      _debugLog('disconnected');
    });

    socket.on('order.created', _handleUserScopeEvent);
    socket.on('order.assigned', _handleUserScopeEvent);
    socket.on('order.updated', _handleUserScopeEvent);
    socket.on('orders.updated', _handleOrderScopeEvent);
  }

  void _rejoinTrackedOrders() {
    for (final orderId in _joinedOrderIds) {
      _emitOrderJoin(orderId);
      _invalidateOrderDetail(orderId);
    }
  }

  void _emitOrderJoin(String orderId) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;

    socket.emitWithAck(
      'orders.join',
      <String, String>{'orderId': orderId},
      ack: (dynamic payload) {
        if (payload is! Map) return;
        final ok = payload['ok'] == true;
        if (ok) return;
        final error = payload['error']?.toString() ?? 'join rejected';
        _debugLog('orders.join rejected for $orderId: $error');
      },
    );
  }

  void _emitOrderLeave(String orderId) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;

    socket.emit('orders.leave', <String, String>{'orderId': orderId});
  }

  void _handleUserScopeEvent(dynamic payload) {
    _invalidateOrdersHistory();

    final orderId = _extractOrderId(payload);
    if (orderId == null) return;
    _invalidateOrderDetail(orderId);
  }

  void _handleOrderScopeEvent(dynamic payload) {
    _invalidateOrdersHistory();

    final orderId = _extractOrderId(payload);
    if (orderId == null) return;
    _invalidateOrderDetail(orderId);
  }

  void _invalidateOrdersHistory() {
    if (_isDisposed) return;
    _ref.invalidate(ordersHistoryViewModelProvider);
  }

  void _invalidateOrderDetail(String orderId) {
    if (_isDisposed) return;
    _ref.invalidate(orderDetailProvider(orderId));
  }

  String? _extractOrderId(dynamic payload) {
    if (payload is! Map) return null;

    final rawId = payload['id'] ?? payload['orderId'];
    if (rawId == null) return null;

    final orderId = rawId.toString().trim();
    return orderId.isEmpty ? null : orderId;
  }

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('OrdersRealtimeService -> $message');
  }
}
