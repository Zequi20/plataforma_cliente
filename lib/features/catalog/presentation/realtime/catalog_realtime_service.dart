import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../../core/config/app_env.dart';
import '../../../auth/domain/entities/app_role.dart';
import '../../../auth/presentation/viewmodels/auth_viewmodel.dart';
import '../../data/repositories/api_catalog_repository.dart';
import '../viewmodels/catalog_revision_provider.dart';
import '../viewmodels/catalog_viewmodel.dart';

final catalogRealtimeServiceProvider = Provider<CatalogRealtimeService>((ref) {
  final service = CatalogRealtimeService(ref);
  ref.onDispose(service.dispose);
  return service;
});

final catalogRealtimeBootstrapProvider = Provider<void>((ref) {
  final service = ref.watch(catalogRealtimeServiceProvider);
  final repository = ref.watch(catalogRepositoryProvider);

  if (repository is! ApiCatalogRepository) {
    service.disconnect();
    return;
  }

  ref.listen<AuthState>(authViewModelProvider, (previous, next) {
    final token = next.accessToken?.trim();
    if (token == null || token.isEmpty || next.user?.role != AppRole.customer) {
      service.disconnect();
      return;
    }
    service.connect(token: token);
  }, fireImmediately: true);
});

class CatalogRealtimeService {
  CatalogRealtimeService(this._ref);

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

    if (_socket != null && _currentToken == normalizedToken) {
      if (!_socket!.connected) _socket!.connect();
      return;
    }

    _closeSocket();
    _currentToken = normalizedToken;
    final bearerToken = normalizedToken.startsWith('Bearer ')
        ? normalizedToken
        : 'Bearer $normalizedToken';
    final socket = io.io(AppEnv.productsSocketBaseUrl, <String, dynamic>{
      'path': AppEnv.productsSocketPath,
      'transports': <String>['websocket'],
      'autoConnect': false,
      'auth': <String, String>{'token': bearerToken},
      'extraHeaders': <String, String>{'Authorization': bearerToken},
      'reconnection': true,
      'reconnectionDelay': 1000,
      'reconnectionDelayMax': 8000,
    });

    socket.onConnect((_) {
      _debugLog('connected');
      _bumpCatalogRevision();
    });
    socket.on('catalog.updated', _handleCatalogUpdated);
    socket.on('connect_error', (error) {
      _debugLog('connect_error: ${error.runtimeType}');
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
    _currentToken = null;
    _closeSocket();
  }

  void _closeSocket() {
    final socket = _socket;
    _socket = null;
    if (socket == null) return;
    socket.disconnect();
    socket.dispose();
  }

  void _handleCatalogUpdated(dynamic payload) {
    if (_isDisposed) return;
    final merchantId = _readMerchantId(payload);
    if (merchantId == null) return;
    _bumpCatalogRevision();
  }

  String? _readMerchantId(dynamic payload) {
    if (payload is! Map) return null;
    final raw = payload['merchantId'] ?? payload['merchant_id'];
    final merchantId = raw?.toString().trim();
    if (merchantId == null || merchantId.isEmpty) return null;
    return merchantId;
  }

  void _bumpCatalogRevision() {
    if (_isDisposed) return;
    final notifier = _ref.read(catalogRevisionProvider.notifier);
    notifier.state += 1;
  }

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('CatalogRealtimeService -> $message');
  }
}
