import 'package:intl/intl.dart';

import 'constants.dart';

class CurrencyFormatter {
  CurrencyFormatter._();

  static String symbolFor(String currency) =>
      AppConstants.currencySymbols[currency.toUpperCase()] ?? '$currency ';

  static String format(
    double amount, {
    String currency = AppConstants.defaultCurrency,
    bool showSign = false,
    int decimalDigits = 2,
  }) {
    final symbol = symbolFor(currency);
    final absAmount = amount.abs();
    final locale = currency.toUpperCase() == 'INR' ? 'en_IN' : 'en_US';
    final formatter = NumberFormat.currency(
      locale: locale,
      symbol: symbol,
      decimalDigits: decimalDigits,
    );
    final formatted = formatter.format(absAmount);
    if (amount < 0) return '-$formatted';
    if (showSign && amount > 0) return '+$formatted';
    return formatted;
  }

  static String formatCompact(
    double amount, {
    String currency = AppConstants.defaultCurrency,
  }) {
    final symbol = symbolFor(currency);
    final locale = currency.toUpperCase() == 'INR' ? 'en_IN' : 'en_US';
    final formatter = NumberFormat.compactCurrency(
      locale: locale,
      symbol: symbol,
      decimalDigits: amount.abs() >= 1000 ? 1 : 0,
    );
    return formatter.format(amount);
  }
}
