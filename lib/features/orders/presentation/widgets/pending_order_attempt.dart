import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/generic_error_dialog.dart';
import '../../application/order_submission_service.dart';
import '../../domain/entities/order_creation_attempt.dart';
import '../../domain/entities/order_summary.dart';
import '../../domain/repositories/orders_repository.dart';
import '../viewmodels/orders_history_viewmodel.dart';
import '../viewmodels/orders_viewmodel.dart';

/// Banner for an unresolved creation attempt (H03). While it is shown the
/// screen does not offer another purchase.
class PendingOrderAttemptCard extends StatelessWidget {
  const PendingOrderAttemptCard({
    super.key,
    required this.attempt,
    required this.isBusy,
    required this.onVerify,
    required this.onReview,
    this.now,
  });

  final OrderCreationAttempt attempt;
  final bool isBusy;
  final VoidCallback onVerify;
  final VoidCallback onReview;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = attempt.summary.totalAmount;
    final canVerify = attempt.canReplayAt(now ?? DateTime.now());
    return Card(
      key: const ValueKey('pending_order_attempt'),
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: AppInsets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tienes un pedido sin confirmar',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              '${attempt.summary.title}'
              '${total == null ? '' : ' · ${CurrencyFormatter.format(total, attempt.summary.currency)}'}. '
              '${canVerify ? 'Verifícalo antes de comprar de nuevo: reenviamos el mismo pedido y no se crea otro.' : 'Ya no podemos verificarlo automáticamente. Revisa tus pedidos en curso antes de comprar de nuevo.'}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (canVerify)
                  FilledButton.tonal(
                    key: const ValueKey('pending_order_attempt_verify'),
                    onPressed: isBusy ? null : onVerify,
                    child: const Text('Verificar pedido'),
                  ),
                TextButton(
                  key: const ValueKey('pending_order_attempt_review'),
                  onPressed: isBusy ? null : onReview,
                  child: const Text('Revisar mis pedidos'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Resends the account's pending attempt (same key and body) and tells the
/// customer what happened. Returns the attempt still pending, or null.
Future<OrderCreationAttempt?> verifyPendingOrderAttempt(
  BuildContext context,
  WidgetRef ref,
) async {
  final accountId = ref.read(currentOrderAccountIdProvider);
  if (accountId == null) return null;
  final outcome = await ref
      .read(orderSubmissionServiceProvider)
      .resumePending(accountId);
  if (!context.mounted || outcome == null) return null;
  switch (outcome) {
    case OrderSubmissionCreated(:final result):
      ref.invalidate(ordersHistoryViewModelProvider);
      final orderId = result.orderId;
      await showGenericErrorDialog(
        context,
        title: 'Tu pedido anterior está confirmado',
        details: orderId == null
            ? 'Puedes seguirlo desde Pedidos.'
            : 'El pedido #$orderId ya existe; no se creó otro. Puedes seguirlo desde Pedidos.',
        acceptLabel: 'Entendido',
      );
      return null;
    case OrderSubmissionRejected(:final error):
      await showGenericErrorDialog(
        context,
        title: 'El pedido anterior no se creó',
        details: '${error.message} Ya puedes revisar y confirmar de nuevo.',
      );
      return null;
    default:
      return showSubmissionOutcomeDialog(context, outcome);
  }
}

/// Dialog for outcomes that leave an attempt open. Returns that attempt.
Future<OrderCreationAttempt?> showSubmissionOutcomeDialog(
  BuildContext context,
  OrderSubmissionOutcome outcome,
) async {
  switch (outcome) {
    case OrderSubmissionUncertain(:final attempt, :final error):
      await showGenericErrorDialog(
        context,
        title: error.failure == OrderCreationFailure.inProgress
            ? 'Tu pedido se está procesando'
            : 'No pudimos confirmar tu pedido',
        details:
            '${error.message} Toca “Verificar pedido” para consultarlo: '
            'reenviamos el mismo pedido y no se creará otro.',
      );
      return attempt;
    case OrderSubmissionBlocked(:final pending):
      await showGenericErrorDialog(
        context,
        title: 'Tienes un pedido sin confirmar',
        details:
            'Antes de hacer otra compra verifica el pedido anterior '
            '(${pending.summary.title}).',
      );
      return pending;
    case OrderSubmissionExpired(:final attempt):
      await showGenericErrorDialog(
        context,
        title: 'Revisa tus pedidos',
        details:
            'No pudimos confirmar si tu pedido anterior se creó y ya no '
            'podemos verificarlo automáticamente. Revisa tus pedidos en '
            'curso antes de comprar de nuevo.',
      );
      return attempt;
    case OrderSubmissionCreated() || OrderSubmissionRejected():
      return null;
  }
}

/// Shows active orders created around the attempt and lets the customer
/// close it once checked. Returns true when the attempt was discarded.
Future<bool> reviewPendingOrderAttempt(
  BuildContext context,
  WidgetRef ref,
  OrderCreationAttempt attempt,
) async {
  final service = ref.read(orderSubmissionServiceProvider);
  List<OrderSummary> matches;
  try {
    matches = await service.possibleMatches(attempt);
  } catch (_) {
    matches = const <OrderSummary>[];
  }
  if (!context.mounted) return false;
  final discard = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('pending_order_attempt_review_dialog'),
      title: const Text('Revisa tus pedidos en curso'),
      content: Text(
        matches.isEmpty
            ? 'No encontramos pedidos en curso de ${attempt.summary.title} '
                  'creados desde ese intento. Si tampoco lo ves en Pedidos, '
                  'puedes descartarlo y comprar de nuevo.'
            : 'Encontramos ${matches.length == 1 ? 'un pedido en curso que puede' : '${matches.length} pedidos en curso que pueden'} '
                  'ser el anterior: '
                  '${matches.map((order) => '#${order.id}').join(', ')}. '
                  'Si es tu pedido, no compres de nuevo.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Volver'),
        ),
        TextButton(
          key: const ValueKey('pending_order_attempt_discard'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Ya revisé, descartar'),
        ),
      ],
    ),
  );
  if (discard != true) return false;
  await service.discardPending(attempt);
  return true;
}
