import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../../core/config/app_env.dart';
import '../../../auth/domain/entities/app_role.dart';
import '../../data/repositories/api_orders_repository.dart';
import '../../domain/entities/courier_location.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../viewmodels/courier_location_viewmodel.dart';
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

  ref.listen<AuthState>(authViewModelProvider, (previous, next) {
    final token = next.accessToken?.trim();
    final role = next.user?.role;
    if (token == null || token.isEmpty || role != AppRole.customer) {
      service.disconnect();
      return;
    }
    service.connect(token: token);
  }, fireImmediately: true);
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
    // courierLocationProvider is autoDispose. Invalidating an order that never
    // reached ASSIGNED would instantiate an unnecessary network request while
    // the tracking page is being removed.
    _ref.invalidate(realtimeCourierLocationProvider(normalizedOrderId));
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
    socket.on('order.price_confirmed', _handleUserScopeEvent);
    socket.on('order.items_updated', _handleUserScopeEvent);
    socket.on('order.deleted', _handleDeletedEvent);
    socket.on('orders.updated', _handleOrderScopeEvent);
    socket.on('courier.location.updated', _handleCourierLocationEvent);
  }

  void _rejoinTrackedOrders() {
    for (final orderId in _joinedOrderIds) {
      _emitOrderJoin(orderId);
      _invalidateOrderDetail(orderId);
      _ref.invalidate(courierLocationProvider(orderId));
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
    final orderIds = _extractOrderIds(payload);
    if (orderIds.isEmpty) {
      _invalidateTrackedOrderDetails();
      return;
    }
    for (final orderId in orderIds) {
      _invalidateOrderDetail(orderId);
    }
  }

  void _handleOrderScopeEvent(dynamic payload) {
    _invalidateOrdersHistory();
    final orderIds = _extractOrderIds(payload);
    if (orderIds.isEmpty) {
      _invalidateTrackedOrderDetails();
      return;
    }
    for (final orderId in orderIds) {
      _invalidateOrderDetail(orderId);
    }
  }

  void _handleDeletedEvent(dynamic payload) {
    _invalidateOrdersHistory();
    final orderIds = _extractOrderIds(payload);
    if (orderIds.isEmpty) {
      _invalidateTrackedOrderDetails();
      return;
    }

    for (final orderId in orderIds) {
      if (_joinedOrderIds.remove(orderId)) {
        _emitOrderLeave(orderId);
      }
      _invalidateOrderDetail(orderId);
      _ref.invalidate(courierLocationProvider(orderId));
      _ref.invalidate(realtimeCourierLocationProvider(orderId));
    }
  }

  void _handleCourierLocationEvent(dynamic payload) {
    if (_isDisposed) return;
    final location = courierLocationFromJson(payload);
    if (location == null || !_joinedOrderIds.contains(location.orderId)) {
      return;
    }

    final provider = realtimeCourierLocationProvider(location.orderId);
    final current = _ref.read(provider);
    if (current != null && !location.capturedAt.isAfter(current.capturedAt)) {
      return;
    }
    _ref.read(provider.notifier).state = location;
  }

  void _invalidateOrdersHistory() {
    if (_isDisposed) return;
    _ref.invalidate(ordersHistoryViewModelProvider);
  }

  void _invalidateOrderDetail(String orderId) {
    if (_isDisposed) return;
    _ref.invalidate(orderDetailProvider(orderId));
  }

  void _invalidateTrackedOrderDetails() {
    for (final orderId in _joinedOrderIds) {
      _invalidateOrderDetail(orderId);
    }
  }

  Set<String> _extractOrderIds(dynamic payload) {
    final ids = <String>{};
    _collectOrderIdFromMap(_asMap(payload), ids);
    return ids;
  }

  Map<dynamic, dynamic>? _asMap(dynamic value) {
    if (value is Map) return value;
    return null;
  }

  void _collectOrderIdFromMap(Map<dynamic, dynamic>? map, Set<String> ids) {
    if (map == null) return;

    _addOrderIdCandidate(map['id'], ids);
    _addOrderIdCandidate(map['orderId'], ids);
    _addOrderIdCandidate(map['order_id'], ids);

    _addOrderIdCandidates(map['orderIds'], ids);
    _addOrderIdCandidates(map['order_ids'], ids);
    _addOrderIdCandidates(map['ids'], ids);

    _collectOrderIdFromMap(_asMap(map['order']), ids);
    _collectOrderIdFromMap(_asMap(map['data']), ids);
    _collectOrderIdFromMap(_asMap(map['payload']), ids);
  }

  void _addOrderIdCandidates(dynamic rawValue, Set<String> ids) {
    if (rawValue is! Iterable) return;
    for (final value in rawValue) {
      if (value is Map) {
        _collectOrderIdFromMap(value, ids);
        continue;
      }
      _addOrderIdCandidate(value, ids);
    }
  }

  void _addOrderIdCandidate(dynamic rawValue, Set<String> ids) {
    if (rawValue == null) return;
    final orderId = rawValue.toString().trim();
    if (orderId.isEmpty) return;
    ids.add(orderId);
  }

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('OrdersRealtimeService -> $message');
  }
}
