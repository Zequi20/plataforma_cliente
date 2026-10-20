import 'dart:math';

import '../data/storage/order_attempt_store.dart';
import '../domain/entities/order_creation_attempt.dart';
import '../domain/entities/order_list_page.dart';
import '../domain/entities/order_summary.dart';
import '../domain/repositories/orders_repository.dart';

sealed class OrderSubmissionOutcome {
  const OrderSubmissionOutcome();
}

/// The API confirmed the order (first answer or replay of the same attempt).
final class OrderSubmissionCreated extends OrderSubmissionOutcome {
  const OrderSubmissionCreated(this.result);

  final OrderCreationResult result;
}

/// Nothing was created (validation or business conflict from the handler).
/// The attempt is resolved; a corrected cart needs a new attempt.
final class OrderSubmissionRejected extends OrderSubmissionOutcome {
  const OrderSubmissionRejected(this.error);

  final OrderCreationException error;
}

/// The order may exist. The attempt is kept: retry it as is or reconcile.
final class OrderSubmissionUncertain extends OrderSubmissionOutcome {
  const OrderSubmissionUncertain(this.attempt, this.error);

  final OrderCreationAttempt attempt;
  final OrderCreationException error;
}

/// Another unresolved attempt exists for this account with a different body.
final class OrderSubmissionBlocked extends OrderSubmissionOutcome {
  const OrderSubmissionBlocked(this.pending);

  final OrderCreationAttempt pending;
}

/// The replay window passed with the outcome still unknown. The app does not
/// resend it; the customer checks the active orders and decides.
final class OrderSubmissionExpired extends OrderSubmissionOutcome {
  const OrderSubmissionExpired(this.attempt);

  final OrderCreationAttempt attempt;
}

/// Creates orders with one idempotency key and one body per logical attempt
/// (H03), persisted before the first send and reused until the outcome is
/// known.
class OrderSubmissionService {
  OrderSubmissionService({
    required OrdersRepository repository,
    required OrderAttemptStore store,
    DateTime Function()? clock,
    String Function()? keyFactory,
  }) : _repository = repository,
       _store = store,
       _clock = clock ?? DateTime.now,
       _keyFactory = keyFactory ?? _randomUuidV4;

  final OrdersRepository _repository;
  final OrderAttemptStore _store;
  final DateTime Function() _clock;
  final String Function() _keyFactory;

  /// Sends in flight per account; a double tap joins the running send.
  final Map<String, Future<OrderSubmissionOutcome>> _inFlight =
      <String, Future<OrderSubmissionOutcome>>{};

  Future<OrderCreationAttempt?> pendingAttempt(String accountId) =>
      _store.read(accountId);

  /// Submits a new purchase, or resends the pending one when [payload] is the
  /// same body. A different body is refused while another attempt is open.
  Future<OrderSubmissionOutcome> submit({
    required String accountId,
    required OrderCreationKind kind,
    required Map<String, Object?> payload,
    required OrderAttemptSummary summary,
  }) {
    final running = _inFlight[accountId];
    if (running != null) return running;

    final future = _submit(
      accountId: accountId,
      kind: kind,
      payload: payload,
      summary: summary,
    );
    _inFlight[accountId] = future;
    return future.whenComplete(() => _inFlight.remove(accountId));
  }

  /// Resends the stored attempt exactly as it was, while the API can still
  /// replay it.
  Future<OrderSubmissionOutcome?> resumePending(String accountId) async {
    final running = _inFlight[accountId];
    if (running != null) return running;
    final pending = await _store.read(accountId);
    if (pending == null) return null;

    final future = _send(pending);
    _inFlight[accountId] = future;
    return future.whenComplete(() => _inFlight.remove(accountId));
  }

  /// Resolves the attempt after the customer checked their orders.
  Future<void> discardPending(OrderCreationAttempt attempt) =>
      _store.clear(attempt.accountId, idempotencyKey: attempt.idempotencyKey);

  /// Active orders created around the attempt, for manual reconciliation
  /// once the replay window is over (or while the API keeps answering 409).
  Future<List<OrderSummary>> possibleMatches(
    OrderCreationAttempt attempt,
  ) async {
    final since = attempt.createdAt.toUtc().subtract(
      const Duration(minutes: 2),
    );
    final matches = <OrderSummary>[];
    String? cursor;
    var pages = 0;
    do {
      final page = await _repository.listOrdersPage(
        scope: OrderListScope.active,
        cursor: cursor,
        limit: 50,
      );
      for (final order in page.orders) {
        final createdAt = order.createdAt?.toUtc();
        if (createdAt != null && createdAt.isBefore(since)) continue;
        final sameKind =
            order.isCustom == (attempt.kind == OrderCreationKind.custom);
        final merchantId = attempt.summary.merchantId;
        final sameMerchant =
            merchantId == null ||
            order.merchantId == null ||
            order.merchantId == merchantId;
        if (sameKind && sameMerchant) matches.add(order);
      }
      cursor = page.hasMore ? page.nextCursor : null;
      pages += 1;
    } while (cursor != null && pages < 10);
    return matches;
  }

  Future<OrderSubmissionOutcome> _submit({
    required String accountId,
    required OrderCreationKind kind,
    required Map<String, Object?> payload,
    required OrderAttemptSummary summary,
  }) async {
    final pending = await _store.read(accountId);
    if (pending != null) {
      if (pending.kind != kind || !pending.hasSamePayload(payload)) {
        return OrderSubmissionBlocked(pending);
      }
      return _send(pending);
    }

    final attempt = OrderCreationAttempt(
      idempotencyKey: _keyFactory(),
      accountId: accountId,
      kind: kind,
      payload: payload,
      createdAt: _clock().toUtc(),
      summary: summary,
    );
    // Persist first: if the app dies while the request is in flight, the next
    // launch finds the attempt instead of offering a second purchase.
    await _store.write(attempt);
    return _send(attempt);
  }

  Future<OrderSubmissionOutcome> _send(OrderCreationAttempt attempt) async {
    final now = _clock();
    if (!attempt.canReplayAt(now)) return OrderSubmissionExpired(attempt);

    final sent = attempt.markSent(now);
    await _store.write(sent);
    try {
      final result = await _repository.submitOrderCreation(sent);
      await discardPending(sent);
      return OrderSubmissionCreated(result);
    } on OrderCreationException catch (error) {
      if (error.isOutcomeUncertain) {
        return OrderSubmissionUncertain(sent, error);
      }
      // The handler answered 4xx: the API released the key and created nothing.
      await discardPending(sent);
      return OrderSubmissionRejected(error);
    } catch (_) {
      return OrderSubmissionUncertain(
        sent,
        const OrderCreationException(
          'No pudimos confirmar si tu pedido se creó.',
          failure: OrderCreationFailure.network,
        ),
      );
    }
  }
}

String _randomUuidV4() {
  final random = Random.secure();
  String hex(int length) => List<String>.generate(
    length,
    (_) => random.nextInt(16).toRadixString(16),
  ).join();
  const variantChars = <String>['8', '9', 'a', 'b'];
  final variant = variantChars[random.nextInt(variantChars.length)];
  return '${hex(8)}-${hex(4)}-4${hex(3)}-$variant${hex(3)}-${hex(12)}';
}
