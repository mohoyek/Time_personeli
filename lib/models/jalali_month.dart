import 'package:shamsi_date/shamsi_date.dart';

import '../core/format.dart';

/// A Jalali (Shamsi) month, used as the payroll period.
///
/// Gregorian `DateTime` values are only used for storage and date math;
/// every user-visible label is Jalali.
class JalaliMonth implements Comparable<JalaliMonth> {
  const JalaliMonth(this.year, this.month);

  final int year;
  final int month;

  factory JalaliMonth.current() {
    final Jalali now = Jalali.now();
    return JalaliMonth(now.year, now.month);
  }

  factory JalaliMonth.fromDate(DateTime date) {
    final Jalali jalali = Jalali.fromDateTime(date);
    return JalaliMonth(jalali.year, jalali.month);
  }

  /// Parses a key like `1404-09`.
  factory JalaliMonth.parse(String key) {
    final List<String> parts = key.split('-');
    final int y = int.tryParse(parts.first) ?? 1400;
    final int m = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
    return JalaliMonth(y, m.clamp(1, 12));
  }

  static JalaliMonth? tryParse(String? key) {
    if (key == null || key.isEmpty) return null;
    final List<String> parts = key.split('-');
    if (parts.length != 2) return null;
    final int? y = int.tryParse(parts[0]);
    final int? m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return null;
    return JalaliMonth(y, m);
  }

  /// Stable database key, latin digits: `1404-09`.
  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  String get label => formatMonthLabel(year, month);

  DateTime get firstDay => DateTime(
        Jalali(year, month, 1).toDateTime().year,
        Jalali(year, month, 1).toDateTime().month,
        Jalali(year, month, 1).toDateTime().day,
      );

  /// Number of days in this month, computed from Gregorian differences so
  /// leap years are correct without hardcoding the 29/30 rule.
  int get length {
    final DateTime start = firstDay;
    final DateTime nextMonthStart = month == 12
        ? DateTime(Jalali(year + 1, 1, 1).toDateTime().year,
            Jalali(year + 1, 1, 1).toDateTime().month, 1)
        : DateTime(Jalali(year, month + 1, 1).toDateTime().year,
            Jalali(year, month + 1, 1).toDateTime().month, 1);
    return nextMonthStart.difference(start).inDays;
  }

  DateTime get lastDay => DateTime(firstDay.year, firstDay.month, length);

  List<DateTime> get days {
    final List<DateTime> result = <DateTime>[];
    for (int day = 1; day <= length; day++) {
      result.add(Jalali(year, month, day).toDateTime());
    }
    // Normalise to midnight so lookups by DateTime equality work.
    return result
        .map((DateTime d) => DateTime(d.year, d.month, d.day))
        .toList(growable: false);
  }

  bool contains(DateTime date) =>
      date.year == firstDay.year &&
      date.month == firstDay.month &&
      date.day >= 1 &&
      date.day <= length;

  JalaliMonth addMonths(int delta) {
    final int zeroBased = (year * 12) + (month - 1) + delta;
    return JalaliMonth(zeroBased ~/ 12, (zeroBased % 12) + 1);
  }

  JalaliMonth get previous => addMonths(-1);

  JalaliMonth get next => addMonths(1);

  @override
  int compareTo(JalaliMonth other) {
    if (year != other.year) return year.compareTo(other.year);
    return month.compareTo(other.month);
  }

  @override
  bool operator ==(Object other) =>
      other is JalaliMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => label;
}
