import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/order_amounts.dart';

/// Texts for the payment of an order. They describe what the customer chose
/// and what is pending; none of them means the money was received.
class OrderPaymentPresenter {
  const OrderPaymentPresenter._();

  /// Null when the order has no payment information (older orders).
  static String? summary({
    required OrderPaymentMethod? method,
    required double? cashAmount,
    required double? changeDue,
    required OrderPaymentStatus? status,
    required String? currency,
  }) {
    if (method == null) return null;
    if (method == OrderPaymentMethod.transfer) {
      return 'Transferencia (elegida; el pago se coordina con el comercio)';
    }
    final cash = cashAmount == null
        ? null
        : CurrencyFormatter.format(cashAmount, currency);
    return switch (status) {
      OrderPaymentStatus.cashAmountPending =>
        'Efectivo: pagás con $cash, pero no alcanza para el total actual',
      OrderPaymentStatus.cashAwaitingTotal =>
        'Efectivo: pagás con $cash. El vuelto se calcula cuando se confirme el precio',
      OrderPaymentStatus.cashAmountNotDeclared ||
      null when cash == null => 'Efectivo',
      _ =>
        changeDue == null
            ? 'Efectivo: pagás con $cash'
            : 'Efectivo: pagás con $cash · vuelto '
                  '${CurrencyFormatter.format(changeDue, currency)}',
    };
  }
}
