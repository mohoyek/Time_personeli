import 'package:shamsi_date/shamsi_date.dart';

import 'labels.dart';

const List<String> _persianDigits = <String>[
  '۰',
  '۱',
  '۲',
  '۳',
  '۴',
  '۵',
  '۶',
  '۷',
  '۸',
  '۹',
];

/// Converts latin digits in [value] to Persian digits.
String toPersianDigits(Object? value) {
  final String text = value?.toString() ?? '';
  final StringBuffer buffer = StringBuffer();
  for (final int rune in text.runes) {
    if (rune >= 0x30 && rune <= 0x39) {
      buffer.write(_persianDigits[rune - 0x30]);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// Converts Persian/Arabic digits back to latin digits.
String toLatinDigits(String text) {
  final StringBuffer buffer = StringBuffer();
  for (final int rune in text.runes) {
    if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + (rune - 0x06F0));
    } else if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + (rune - 0x0660));
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

String _groupThousands(String digits) {
  final StringBuffer buffer = StringBuffer();
  final int length = digits.length;
  for (int i = 0; i < length; i++) {
    if (i > 0 && (length - i) % 3 == 0) buffer.write('٬');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Formats a rial amount as a grouped Persian number, without currency word.
String formatNumber(num value, {int decimals = 0}) {
  final bool negative = value < 0;
  final double abs = value.abs().toDouble();
  String text;
  if (decimals > 0) {
    text = abs.toStringAsFixed(decimals);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'0+$'), '');
      text = text.replaceFirst(RegExp(r'\.$'), '');
    }
  } else {
    text = abs.round().toString();
  }
  final List<String> parts = text.split('.');
  String result = _groupThousands(parts.first);
  if (parts.length > 1 && parts.last.isNotEmpty) result = '$result٫${parts.last}';
  return toPersianDigits(negative ? '-$result' : result);
}

/// Formats a rial amount with the currency suffix.
String formatRial(num value) => '${formatNumber(value)} ریال';

/// Formats a rial amount in toman, commonly used for talking about salaries.
String formatToman(num value) => '${formatNumber(value / 10)} تومان';

/// Formats hours like 8 or 8.5.
String formatHours(num hours) => formatNumber(hours, decimals: 2);

/// Full Persian text for a duration in minutes.
///
/// 140 -> «۲ ساعت و ۲۰ دقیقه», 60 -> «۱ ساعت», 45 -> «۴۵ دقیقه»,
/// 0 -> «۰ دقیقه».
String formatMinutes(int minutes) {
  final int total = minutes.abs();
  final int hours = total ~/ 60;
  final int rest = total % 60;
  final String sign = minutes < 0 ? '-' : '';
  if (hours == 0) return '$sign${toPersianDigits(rest)} دقیقه';
  if (rest == 0) return '$sign${toPersianDigits(hours)} ساعت';
  return '$sign${toPersianDigits(hours)} ساعت و ${toPersianDigits(rest)} دقیقه';
}

/// Dense `H:MM` text for tables, for example «۲:۲۰».
String formatMinutesCompact(int minutes) {
  final int total = minutes.abs();
  final int hours = total ~/ 60;
  final int rest = total % 60;
  final String sign = minutes < 0 ? '-' : '';
  return toPersianDigits('$sign$hours:${rest.toString().padLeft(2, '0')}');
}

/// Clock text for a minute-of-day value, for example 555 -> «۰۹:۱۵».
String formatClockMinutes(int minutesOfDay) {
  final int total = minutesOfDay % 1440;
  final String hh = (total ~/ 60).toString().padLeft(2, '0');
  final String mm = (total % 60).toString().padLeft(2, '0');
  return toPersianDigits('$hh:$mm');
}

String formatPercent(double rate) => '${formatNumber(rate * 100, decimals: 2)}٪';

/// ISO date key used inside the database: yyyy-MM-dd (Gregorian).
String dateKey(DateTime date) {
  final String y = date.year.toString().padLeft(4, '0');
  final String m = date.month.toString().padLeft(2, '0');
  final String d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime? parseDateKey(String? value) {
  if (value == null || value.isEmpty) return null;
  final List<String> parts = value.split('-');
  if (parts.length != 3) return null;
  final int? y = int.tryParse(parts[0]);
  final int? m = int.tryParse(parts[1]);
  final int? d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

/// Converts [date] to Jalali using its calendar day only, so a time of day or
/// a UTC flag can never shift the day at a month boundary.
Jalali toJalali(DateTime date) =>
    Jalali.fromDateTime(DateTime(date.year, date.month, date.day));

String formatDate(DateTime date) {
  final Jalali j = toJalali(date);
  return toPersianDigits(
    '${j.year}/${j.month.toString().padLeft(2, '0')}/'
    '${j.day.toString().padLeft(2, '0')}',
  );
}

String formatDateLong(DateTime date) {
  final Jalali j = toJalali(date);
  return toPersianDigits('${j.day} ${jalaliMonthNames[j.month - 1]} ${j.year}');
}

/// Index 0 = Saturday, index 6 = Friday (the Persian visual week).
int persianWeekdayIndex(DateTime date) => (date.weekday - 6) % 7;

String formatWeekday(DateTime date) =>
    jalaliWeekdayNames[persianWeekdayIndex(date)];

String formatMonthLabel(int year, int month) =>
    toPersianDigits('${jalaliMonthNames[month - 1]} $year');

String formatDateTime(DateTime date) {
  final String hh = date.hour.toString().padLeft(2, '0');
  final String mm = date.minute.toString().padLeft(2, '0');
  return '${formatDate(date)} - ${toPersianDigits('$hh:$mm')}';
}

/// Removes the thousand separators and converts Persian/Arabic digits and the
/// Persian decimal separator to the forms Dart can parse.
String normaliseNumberText(String input) => toLatinDigits(input)
    .replaceAll('٬', '')
    .replaceAll(",", '')
    .replaceAll('\u066C', '')
    .replaceAll('\u200F', '')
    .replaceAll('\u200E', '')
    .replaceAll('\u061C', '')
    .replaceAll('٫', '.')
    .replaceAll('\u060C', '')
    .replaceAll(' ', '')
    .replaceAll('−', '-')
    .trim();

/// Parses a typed number. Returns null when the text is not a plain number.
///
/// This is the single parse helper of the app: thousand separators, Persian
/// and Arabic digits and the Persian decimal separator are accepted.
num? parseNumber(String input) {
  final String cleaned = normaliseNumberText(input);
  if (cleaned.isEmpty) return null;
  if (!RegExp(r'^-?\d+(\.\d*)?$').hasMatch(cleaned)) return null;
  return num.tryParse(cleaned);
}

/// Parses a number typed by the user (Persian or latin digits).
double parseDecimal(String input) => parseNumber(input)?.toDouble() ?? 0;

int parseInteger(String input) => parseNumber(input)?.round() ?? 0;

/// Parses an integer amount, keeping the sign. Null when empty or invalid.
int? parseIntegerOrNull(String input) {
  final num? value = parseNumber(input);
  return value?.round();
}
