import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Which creation endpoint an attempt targets.
enum OrderCreationKind {
  catalog(apiValue: 'CATALOG', path: '/orders'),
  custom(apiValue: 'CUSTOM', path: '/orders/custom');

  const OrderCreationKind({required this.apiValue, required this.path});

  final String apiValue;
  final String path;
}

OrderCreationKind? orderCreationKindFromRaw(Object? raw) {
  final normalized = raw?.toString().trim().toUpperCase();
  for (final kind in OrderCreationKind.values) {
    if (kind.apiValue == normalized) return kind;
  }
  return null;
}

/// What the customer recognizes when the app asks to reconcile an attempt.
@immutable
class OrderAttemptSummary {
  const OrderAttemptSummary({
    required this.title,
    this.merchantId,
    this.totalAmount,
    this.currency,
  });

  final String title;
  final String? merchantId;
  final num? totalAmount;
  final String? currency;

  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    if (merchantId != null) 'merchantId': merchantId,
    if (totalAmount != null) 'totalAmount': totalAmount,
    if (currency != null) 'currency': currency,
  };

  static OrderAttemptSummary fromJson(Map<String, Object?> json) {
    final total = json['totalAmount'];
    return OrderAttemptSummary(
      title: json['title']?.toString() ?? 'Pedido',
      merchantId: json['merchantId']?.toString(),
      totalAmount: total is num ? total : null,
      currency: json['currency']?.toString(),
    );
  }
}

/// One logical order creation (H03).
///
/// The idempotency key and the exact JSON body are kept together and reused
/// for every retry of the same purchase: after a timeout, a lost response, a
/// double tap, closing the screen or restarting the app. The orders API
/// replays the original 201 for the same account, operation, key and body
/// during 24 hours, so a retry never creates a second order.
///
/// The attempt belongs to one account and never stores tokens; renewing the
/// access token keeps the same attempt.
@immutable
class OrderCreationAttempt {
  const OrderCreationAttempt({
    required this.idempotencyKey,
    required this.accountId,
    required this.kind,
    required this.payload,
    required this.createdAt,
    required this.summary,
    this.lastSentAt,
  });

  /// API replay window (H02), minus a margin so the app never sends a key
  /// the server may already have expired.
  static const Duration replayWindow = Duration(hours: 24);
  static const Duration replaySafetyMargin = Duration(minutes: 10);

  final String idempotencyKey;
  final String accountId;
  final OrderCreationKind kind;

  /// Exact request body. It is sent unchanged on every retry; editing it
  /// requires a new attempt once this one is resolved.
  final Map<String, Object?> payload;
  final DateTime createdAt;
  final DateTime? lastSentAt;
  final OrderAttemptSummary summary;

  /// The window starts when the server first saw the key, at the latest when
  /// it was first sent; [createdAt] is earlier, so this is conservative.
  bool canReplayAt(DateTime now) => now.toUtc().isBefore(
    createdAt.toUtc().add(replayWindow - replaySafetyMargin),
  );

  bool hasSamePayload(Map<String, Object?> other) =>
      canonicalOrderPayload(payload) == canonicalOrderPayload(other);

  OrderCreationAttempt markSent(DateTime at) => OrderCreationAttempt(
    idempotencyKey: idempotencyKey,
    accountId: accountId,
    kind: kind,
    payload: payload,
    createdAt: createdAt,
    summary: summary,
    lastSentAt: at.toUtc(),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'idempotencyKey': idempotencyKey,
    'accountId': accountId,
    'kind': kind.apiValue,
    'payload': payload,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (lastSentAt != null) 'lastSentAt': lastSentAt!.toUtc().toIso8601String(),
    'summary': summary.toJson(),
  };

  /// Returns null for anything that is not a complete version 1 attempt.
  static OrderCreationAttempt? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = raw.map((key, value) => MapEntry(key.toString(), value));
    final kind = orderCreationKindFromRaw(json['kind']);
    final key = json['idempotencyKey']?.toString().trim() ?? '';
    final accountId = json['accountId']?.toString().trim() ?? '';
    final payload = json['payload'];
    final createdAt = DateTime.tryParse(json['createdAt']?.toString() ?? '');
    final summary = json['summary'];
    if (json['version'] != 1 ||
        kind == null ||
        key.isEmpty ||
        accountId.isEmpty ||
        payload is! Map ||
        createdAt == null) {
      return null;
    }
    return OrderCreationAttempt(
      idempotencyKey: key,
      accountId: accountId,
      kind: kind,
      payload: payload.map((key, value) => MapEntry(key.toString(), value)),
      createdAt: createdAt.toUtc(),
      lastSentAt: DateTime.tryParse(json['lastSentAt']?.toString() ?? ''),
      summary: summary is Map
          ? OrderAttemptSummary.fromJson(
              summary.map((key, value) => MapEntry(key.toString(), value)),
            )
          : const OrderAttemptSummary(title: 'Pedido'),
    );
  }
}

/// JSON text used to compare bodies. The server hashes the serialized body,
/// so key order matters: payloads are built and replayed in the same order.
String canonicalOrderPayload(Map<String, Object?> payload) =>
    jsonEncode(payload);
