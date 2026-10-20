import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/entities/order_creation_attempt.dart';

/// Keeps at most one unresolved creation attempt per account. Entries are
/// keyed by account id, so another account on the same device never reads,
/// shows or resends them.
abstract interface class OrderAttemptStore {
  Future<OrderCreationAttempt?> read(String accountId);

  Future<void> write(OrderCreationAttempt attempt);

  /// Removes the attempt only if it is still [idempotencyKey], so resolving a
  /// stale attempt never deletes a newer one.
  Future<void> clear(String accountId, {required String idempotencyKey});
}

class SecureOrderAttemptStore implements OrderAttemptStore {
  SecureOrderAttemptStore({
    FlutterSecureStorage? storage,
    this.operationTimeout = const Duration(seconds: 3),
  }) : _storage = storage ?? const FlutterSecureStorage();

  static const String _keyPrefix = 'orders_pending_attempt_v1_';

  /// A keystore that never answers must not freeze checkout.
  final Duration operationTimeout;

  final FlutterSecureStorage _storage;

  /// Used when the platform has no secure storage (tests, unsupported
  /// desktop targets). The attempt then lives until the app closes.
  final InMemoryOrderAttemptStore _fallback = InMemoryOrderAttemptStore();
  bool _useFallback = false;

  String _storageKey(String accountId) =>
      '$_keyPrefix${base64Url.encode(utf8.encode(accountId))}';

  @override
  Future<OrderCreationAttempt?> read(String accountId) async {
    if (_useFallback) return _fallback.read(accountId);
    try {
      final raw = await _storage
          .read(key: _storageKey(accountId))
          .timeout(operationTimeout);
      if (raw == null || raw.isEmpty) return null;
      final attempt = OrderCreationAttempt.fromJson(jsonDecode(raw));
      // Never hand an attempt to a different account than the one asked for.
      return attempt?.accountId == accountId ? attempt : null;
    } on FormatException {
      return null;
    } on TimeoutException catch (error) {
      return _degrade(error, () => _fallback.read(accountId));
    } on PlatformException catch (error) {
      return _degrade(error, () => _fallback.read(accountId));
    } on MissingPluginException catch (error) {
      return _degrade(error, () => _fallback.read(accountId));
    }
  }

  @override
  Future<void> write(OrderCreationAttempt attempt) async {
    if (_useFallback) return _fallback.write(attempt);
    try {
      await _storage
          .write(
            key: _storageKey(attempt.accountId),
            value: jsonEncode(attempt.toJson()),
          )
          .timeout(operationTimeout);
    } on TimeoutException catch (error) {
      await _degrade(error, () => _fallback.write(attempt));
    } on PlatformException catch (error) {
      await _degrade(error, () => _fallback.write(attempt));
    } on MissingPluginException catch (error) {
      await _degrade(error, () => _fallback.write(attempt));
    }
  }

  @override
  Future<void> clear(String accountId, {required String idempotencyKey}) async {
    if (_useFallback) {
      return _fallback.clear(accountId, idempotencyKey: idempotencyKey);
    }
    final current = await read(accountId);
    if (current != null && current.idempotencyKey != idempotencyKey) return;
    try {
      await _storage
          .delete(key: _storageKey(accountId))
          .timeout(operationTimeout);
    } on TimeoutException catch (error) {
      await _degrade(
        error,
        () => _fallback.clear(accountId, idempotencyKey: idempotencyKey),
      );
    } on PlatformException catch (error) {
      await _degrade(
        error,
        () => _fallback.clear(accountId, idempotencyKey: idempotencyKey),
      );
    } on MissingPluginException catch (error) {
      await _degrade(
        error,
        () => _fallback.clear(accountId, idempotencyKey: idempotencyKey),
      );
    }
  }

  Future<T> _degrade<T>(Object error, Future<T> Function() action) {
    if (!_useFallback) {
      _useFallback = true;
      debugPrint('Secure storage unavailable for order attempts: $error');
    }
    return action();
  }
}

class InMemoryOrderAttemptStore implements OrderAttemptStore {
  final Map<String, String> _entries = <String, String>{};

  @override
  Future<OrderCreationAttempt?> read(String accountId) async {
    final raw = _entries[accountId];
    if (raw == null) return null;
    return OrderCreationAttempt.fromJson(jsonDecode(raw));
  }

  @override
  Future<void> write(OrderCreationAttempt attempt) async {
    // Stored as JSON so tests exercise the same round trip as the device.
    _entries[attempt.accountId] = jsonEncode(attempt.toJson());
  }

  @override
  Future<void> clear(String accountId, {required String idempotencyKey}) async {
    final current = await read(accountId);
    if (current == null || current.idempotencyKey == idempotencyKey) {
      _entries.remove(accountId);
    }
  }
}
