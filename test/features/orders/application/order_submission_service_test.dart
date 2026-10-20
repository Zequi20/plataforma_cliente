import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/features/orders/application/order_submission_service.dart';
import 'package:y4pido_app/features/orders/data/repositories/fake_orders_repository.dart';
import 'package:y4pido_app/features/orders/data/storage/order_attempt_store.dart';
import 'package:y4pido_app/features/orders/domain/entities/order_creation_attempt.dart';
import 'package:y4pido_app/features/orders/domain/repositories/orders_repository.dart';

/// Stands in for the API: it stores the first answer per key and replays it,
/// and can lose the response of a request it did process.
class _ApiDouble extends FakeOrdersRepository {
  _ApiDouble() : super(artificialDelay: Duration.zero);

  final List<OrderCreationAttempt> sent = <OrderCreationAttempt>[];
  int responsesToLose = 0;
  OrderCreationException? nextError;

  @override
  Future<OrderCreationResult> submitOrderCreation(
    OrderCreationAttempt attempt,
  ) async {
    sent.add(attempt);
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    final result = await super.submitOrderCreation(attempt);
    if (responsesToLose > 0) {
      responsesToLose -= 1;
      // The order was committed; only the response is lost.
      throw const OrderCreationException(
        'timeout',
        failure: OrderCreationFailure.network,
      );
    }
    return result;
  }

  int get createdOrders =>
      sent.map((attempt) => attempt.idempotencyKey).toSet().length;
}

const _payload = <String, Object?>{
  'merchantId': 101,
  'fulfillmentType': 'PICKUP',
  'currency': 'PYG',
  'items': <Object?>[
    <String, Object?>{'productId': 1, 'quantity': 1, 'unitPrice': 20000},
  ],
  'acceptedAmounts': <String, Object?>{
    'subtotal': 20000,
    'deliveryFee': 0,
    'total': 20000,
    'currency': 'PYG',
  },
};

void main() {
  late _ApiDouble api;
  late InMemoryOrderAttemptStore store;
  late DateTime now;
  var keys = 0;

  OrderSubmissionService service() => OrderSubmissionService(
    repository: api,
    store: store,
    clock: () => now,
    keyFactory: () => 'key-${++keys}',
  );

  Future<OrderSubmissionOutcome> submit(
    OrderSubmissionService service, {
    String accountId = 'user:201',
    Map<String, Object?> payload = _payload,
  }) => service.submit(
    accountId: accountId,
    kind: OrderCreationKind.catalog,
    payload: payload,
    summary: const OrderAttemptSummary(title: 'Comercio', merchantId: '101'),
  );

  setUp(() {
    api = _ApiDouble();
    store = InMemoryOrderAttemptStore();
    now = DateTime.now().toUtc();
    keys = 0;
  });

  test('a lost response is replayed with the same key and body, '
      'returning the same order', () async {
    api.responsesToLose = 1;
    final submissions = service();

    final first = await submit(submissions);
    expect(first, isA<OrderSubmissionUncertain>());

    final retry = await submit(submissions);
    expect(retry, isA<OrderSubmissionCreated>());
    final result = (retry as OrderSubmissionCreated).result;
    expect(result.isReplay, isTrue);
    expect(result.orderId, 'o_2000');

    expect(api.sent.map((attempt) => attempt.idempotencyKey), <String>[
      'key-1',
      'key-1',
    ]);
    expect(
      canonicalOrderPayload(api.sent[0].payload),
      canonicalOrderPayload(api.sent[1].payload),
    );
    expect(api.createdOrders, 1);
    expect(await store.read('user:201'), isNull);
  });

  test(
    'an uncertain attempt survives a restart and is resumed as is',
    () async {
      api.responsesToLose = 1;
      await submit(service());

      // New process: new service instance, same private store.
      final restarted = service();
      final pending = await restarted.pendingAttempt('user:201');
      expect(pending?.idempotencyKey, 'key-1');
      expect(pending?.toJson().toString(), isNot(contains('Bearer')));

      final outcome = await restarted.resumePending('user:201');
      expect(outcome, isA<OrderSubmissionCreated>());
      expect(api.sent.last.idempotencyKey, 'key-1');
      expect(api.createdOrders, 1);
    },
  );

  test(
    'a new purchase after the previous one resolved uses a new key',
    () async {
      final submissions = service();
      expect(await submit(submissions), isA<OrderSubmissionCreated>());

      final other = Map<String, Object?>.of(_payload)
        ..['notes'] = 'otra compra';
      expect(
        await submit(submissions, payload: other),
        isA<OrderSubmissionCreated>(),
      );

      expect(api.sent.map((attempt) => attempt.idempotencyKey), <String>[
        'key-1',
        'key-2',
      ]);
    },
  );

  test(
    'a different cart is refused while an attempt is still uncertain',
    () async {
      api.responsesToLose = 1;
      final submissions = service();
      await submit(submissions);

      final changed = Map<String, Object?>.of(_payload)..['notes'] = 'cambio';
      final outcome = await submit(submissions, payload: changed);

      expect(outcome, isA<OrderSubmissionBlocked>());
      expect(api.sent, hasLength(1));
    },
  );

  test('409 in progress keeps the key and never creates another one', () async {
    api.nextError = const OrderCreationException(
      'in progress',
      failure: OrderCreationFailure.inProgress,
      statusCode: 409,
    );
    final submissions = service();

    expect(await submit(submissions), isA<OrderSubmissionUncertain>());
    expect(await submit(submissions), isA<OrderSubmissionCreated>());
    expect(api.sent.map((attempt) => attempt.idempotencyKey).toSet(), <String>{
      'key-1',
    });
  });

  test(
    'a definitive rejection resolves the attempt (nothing was created)',
    () async {
      api.nextError = const OrderCreationException(
        'amounts changed',
        failure: OrderCreationFailure.amountsChanged,
        statusCode: 409,
      );
      final submissions = service();

      expect(await submit(submissions), isA<OrderSubmissionRejected>());
      expect(await store.read('user:201'), isNull);
    },
  );

  test('another account never sees nor resends the attempt', () async {
    api.responsesToLose = 1;
    final submissions = service();
    await submit(submissions);

    expect(await submissions.pendingAttempt('user:999'), isNull);
    expect(await submissions.resumePending('user:999'), isNull);
    final otherAccount = await submit(submissions, accountId: 'user:999');
    expect(otherAccount, isA<OrderSubmissionCreated>());
    expect(api.sent.last.idempotencyKey, 'key-2');
    expect(
      (await submissions.pendingAttempt('user:201'))?.idempotencyKey,
      'key-1',
    );
  });

  test('after the 24 h window the uncertain attempt is not resent', () async {
    api.responsesToLose = 1;
    final submissions = service();
    await submit(submissions);

    now = now.add(const Duration(hours: 24));
    final outcome = await submissions.resumePending('user:201');

    expect(outcome, isA<OrderSubmissionExpired>());
    expect(api.sent, hasLength(1));

    final expired = (outcome! as OrderSubmissionExpired).attempt;
    final matches = await submissions.possibleMatches(expired);
    expect(matches.map((order) => order.id), contains('o_2000'));
    await submissions.discardPending(expired);
    expect(await store.read('user:201'), isNull);
  });

  test('a double tap joins the send in flight', () async {
    final submissions = service();
    final results = await Future.wait(<Future<OrderSubmissionOutcome>>[
      submit(submissions),
      submit(submissions),
    ]);

    expect(
      results.every((outcome) => outcome is OrderSubmissionCreated),
      isTrue,
    );
    expect(api.sent, hasLength(1));
  });
}
