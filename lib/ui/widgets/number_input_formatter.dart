import 'package:flutter/services.dart';

import '../../core/format.dart';

/// Shows thousand separators while the user types and keeps only the digits.
///
/// Latin and Persian digits are accepted; every other character is rejected
/// (the field keeps its old value). The stored value is read with
/// [parseNumber], so the separators never reach the database.
class ThousandsInputFormatter extends TextInputFormatter {
  const ThousandsInputFormatter({this.decimals = 0, this.allowNegative = false});

  /// 0 for money amounts and whole minutes, 2 for hours and percentages.
  final int decimals;
  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String cleaned = normaliseNumberText(newValue.text);
    if (cleaned.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    final bool trailingDecimal =
        decimals > 0 && (cleaned.endsWith('.'));
    final String body =
        trailingDecimal ? cleaned.substring(0, cleaned.length - 1) : cleaned;
    final num? value = num.tryParse(body);
    if (value == null) return oldValue;
    if (!allowNegative && value < 0) return oldValue;

    String text = formatNumber(value, decimals: decimals);
    if (trailingDecimal) text = '$text٫';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Rejects every non-digit, so a minute or an hour field cannot hold letters.
class DigitsOnlyFormatter extends TextInputFormatter {
  const DigitsOnlyFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;
    final String latin = toLatinDigits(newValue.text);
    if (!RegExp(r'^\d+$').hasMatch(latin)) return oldValue;
    return newValue;
  }
}
