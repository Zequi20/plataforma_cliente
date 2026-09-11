import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/api_datetime.dart';
import '../../domain/entities/order_detail.dart';
import '../../domain/entities/order_summary.dart';

final orderRealtimeUpdatesProvider =
    NotifierProvider<OrderRealtimeUpdates, Map<String, OrderRealtimeUpdate>>(
      OrderRealtimeUpdates.new,
    );

@immutable
class OrderRealtimeUpdate {
  const OrderRealtimeUpdate({
    required this.orderId,
    this.status,
    this.version,
    this.updatedAt,
    this.estimatedDeliveryAt,
  });

  final String orderId;
  final String? status;
  final int? version;
  final DateTime? updatedAt;
  final DateTime? estimatedDeliveryAt;
}

class OrderRealtimeUpdates extends Notifier<Map<String, OrderRealtimeUpdate>> {
  @override
  Map<String, OrderRealtimeUpdate> build() {
    return const <String, OrderRealtimeUpdate>{};
  }

  void apply(OrderRealtimeUpdate update) {
    final current = state[update.orderId];
    if (current != null && _isOlderThan(update, current)) return;
    final merged = current == null
        ? update
        : OrderRealtimeUpdate(
            orderId: update.orderId,
            status: update.status ?? current.status,
            version: update.version ?? current.version,
            updatedAt: update.updatedAt ?? current.updatedAt,
            estimatedDeliveryAt:
                update.estimatedDeliveryAt ?? current.estimatedDeliveryAt,
          );
    state = <String, OrderRealtimeUpdate>{...state, update.orderId: merged};
  }

  void remove(String orderId) {
    if (!state.containsKey(orderId)) return;
    state = <String, OrderRealtimeUpdate>{
      for (final entry in state.entries)
        if (entry.key != orderId) entry.key: entry.value,
    };
  }

  void clear() {
    if (state.isEmpty) return;
    state = const <String, OrderRealtimeUpdate>{};
  }

  bool _isOlderThan(OrderRealtimeUpdate incoming, OrderRealtimeUpdate current) {
    final incomingVersion = incoming.version;
    final currentVersion = current.version;
    if (incomingVersion != null && currentVersion != null) {
      return incomingVersion < currentVersion;
    }

    final incomingUpdatedAt = incoming.updatedAt;
    final currentUpdatedAt = current.updatedAt;
    if (incomingUpdatedAt != null && currentUpdatedAt != null) {
      return incomingUpdatedAt.isBefore(currentUpdatedAt);
    }
    return false;
  }
}

OrderRealtimeUpdate? orderRealtimeUpdateFromPayload(dynamic payload) {
  for (final map in _candidateMaps(payload)) {
    final orderId = _readOrderId(map);
    if (orderId == null) continue;

    final status = _readText(map, const <String>[
      'status',
      'orderStatus',
      'order_status',
      'toStatus',
      'to_status',
    ]);
    final version = _readInt(map, const <String>['version', 'orderVersion']);
    final updatedAt = _readDateTime(map, const <String>[
      'updatedAt',
      'updated_at',
      'changedAt',
      'changed_at',
    ]);
    final estimatedDeliveryAt = _readDateTime(map, const <String>[
      'estimatedDeliveryAt',
      'estimated_delivery_at',
    ]);
    if (status == null &&
        version == null &&
        updatedAt == null &&
        estimatedDeliveryAt == null) {
      continue;
    }

    return OrderRealtimeUpdate(
      orderId: orderId,
      status: status,
      version: version,
      updatedAt: updatedAt,
      estimatedDeliveryAt: estimatedDeliveryAt,
    );
  }
  return null;
}

Set<String> orderIdsFromRealtimePayload(dynamic payload) {
  final ids = <String>{};
  for (final map in _candidateMaps(payload)) {
    final orderId = _readOrderId(map);
    if (orderId != null) ids.add(orderId);

    for (final key in const <String>['orderIds', 'order_ids', 'ids']) {
      final values = map[key];
      if (values is! Iterable || values is String) continue;
      for (final value in values) {
        final candidate = value?.toString().trim();
        if (candidate != null && candidate.isNotEmpty) ids.add(candidate);
      }
    }
  }
  return ids;
}

OrderSummary orderSummaryWithRealtimeUpdate(
  OrderSummary order,
  OrderRealtimeUpdate? update,
) {
  if (update == null ||
      !_shouldApplyUpdate(
        update,
        currentVersion: order.version,
        currentUpdatedAt: order.updatedAt,
      )) {
    return order;
  }

  return order.copyWith(
    status: update.status,
    version: update.version,
    updatedAt: update.updatedAt,
    estimatedDeliveryAt: update.estimatedDeliveryAt,
  );
}

OrderDetail orderDetailWithRealtimeUpdate(
  OrderDetail order,
  OrderRealtimeUpdate? update,
) {
  if (update == null ||
      !_shouldApplyUpdate(
        update,
        currentVersion: order.version,
        currentUpdatedAt: order.updatedAt,
      )) {
    return order;
  }

  return order.copyWith(
    status: update.status,
    version: update.version,
    updatedAt: update.updatedAt,
    estimatedDeliveryAt: update.estimatedDeliveryAt,
  );
}

bool _shouldApplyUpdate(
  OrderRealtimeUpdate update, {
  required int? currentVersion,
  required DateTime? currentUpdatedAt,
}) {
  final updateVersion = update.version;
  if (updateVersion != null && currentVersion != null) {
    return updateVersion >= currentVersion;
  }

  final updateUpdatedAt = update.updatedAt;
  if (updateUpdatedAt != null && currentUpdatedAt != null) {
    return !updateUpdatedAt.isBefore(currentUpdatedAt);
  }
  return true;
}

Iterable<Map<dynamic, dynamic>> _candidateMaps(dynamic payload) sync* {
  if (payload is! Map) return;
  yield payload;

  for (final key in const <String>['order', 'data', 'payload', 'snapshot']) {
    yield* _candidateMaps(payload[key]);
  }
}

String? _readOrderId(Map<dynamic, dynamic> map) {
  final explicitId = _readText(map, const <String>['orderId', 'order_id']);
  if (explicitId != null) return explicitId;

  final hasOrderFields = const <String>[
    'status',
    'orderStatus',
    'order_status',
    'version',
    'orderVersion',
    'updatedAt',
    'updated_at',
    'estimatedDeliveryAt',
    'estimated_delivery_at',
  ].any(map.containsKey);
  if (!hasOrderFields) return null;
  return _readText(map, const <String>['id']);
}

String? _readText(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

int? _readInt(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    final parsed = int.tryParse(value?.toString().trim() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

DateTime? _readDateTime(Map<dynamic, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final raw = map[key]?.toString().trim();
    if (raw == null || raw.isEmpty) continue;
    final parsed = parseApiInstant(raw);
    if (parsed != null) return parsed;
  }
  return null;
}
