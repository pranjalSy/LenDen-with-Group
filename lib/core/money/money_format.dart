import 'package:intl/intl.dart';

import 'money.dart';

/// How digits are grouped: Indian 1,00,000 or International 100,000.
enum NumberStyle { indian, international }

/// The currencies LenDen offers. All have 2 decimals; only the symbol changes,
/// amounts are never converted.
const List<String> kCurrencies = <String>[
  'INR', 'USD', 'EUR', 'GBP', 'AED', 'SAR', 'CAD', 'AUD', 'SGD', //
];

/// Formats [Money] for display.
///
/// Decimals show only when the paise are not zero: ₹200, but ₹333.34.
/// The sign is never printed: screens say "You'll get" or "You owe" instead,
/// or add their own + / − in colour.
class MoneyFormatter {
  MoneyFormatter({this.style = NumberStyle.indian, this.currencyCode = 'INR'})
      : _grouping = NumberFormat.decimalPattern(
          style == NumberStyle.indian ? 'en_IN' : 'en_US',
        );

  final NumberStyle style;
  final String currencyCode;
  final NumberFormat _grouping;

  /// The currency symbol, e.g. ₹ or $.
  String get symbol {
    if (currencyCode == 'INR') return '₹';
    return NumberFormat.simpleCurrency(name: currencyCode).currencySymbol;
  }

  /// The number without symbol or sign: "1,00,000" or "333.34".
  String number(Money m) {
    // Group the whole part as an int, so no double ever touches the amount.
    final whole = _grouping.format(m.unitsPart);
    if (m.paisePart == 0) return whole;
    return '$whole.${m.paisePart.toString().padLeft(2, '0')}';
  }

  /// Symbol and number: "₹1,00,000".
  String format(Money m) => '$symbol${number(m)}';
}
