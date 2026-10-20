import 'package:intl/intl.dart';

class CurrencyFormatter {
  CurrencyFormatter._();

  static final NumberFormat _guaraniWholeFormatter =
      NumberFormat.decimalPattern('es_PY');
  static final NumberFormat _guaraniDecimalFormatter =
      NumberFormat.decimalPattern('es_PY')
        ..minimumFractionDigits = 2
        ..maximumFractionDigits = 2;
  static final NumberFormat _otherCurrencyFormatter =
      NumberFormat.decimalPattern('es_PY')
        ..minimumFractionDigits = 2
        ..maximumFractionDigits = 2;

  static String formatGuarani(num amount) {
    final hasFraction = amount != amount.truncateToDouble();
    final formatter = hasFraction
        ? _guaraniDecimalFormatter
        : _guaraniWholeFormatter;
    return '₲ ${formatter.format(amount)}';
  }

  /// Formats [amount] in the currency the API labelled it with. Only PYG uses
  /// the guaraní format; any other code (orders stored before the PYG-only
  /// policy) keeps its own code so it is never read as guaraníes. A missing
  /// currency is treated as PYG, the only currency Y4pido operates in.
  static String format(num amount, String? currency) {
    final code = currency?.trim().toUpperCase();
    if (code == null || code.isEmpty || code == 'PYG') {
      return formatGuarani(amount);
    }
    return '$code ${_otherCurrencyFormatter.format(amount)}';
  }
}
