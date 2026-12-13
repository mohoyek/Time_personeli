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

  DateTime get firstDay {
    final DateTime date = Jalali(year, month, 1).toDateTime();
    return DateTime(date.year, date.month, date.day);
  }

  /// Number of days in this month, computed from Gregorian differences so
  /// leap years are correct without hardcoding the 29/30 rule.
  int get length {
    final Jalali next =
        month == 12 ? Jalali(year + 1, 1, 1) : Jalali(year, month + 1, 1);
    final DateTime nextDate = next.toDateTime();
    final DateTime nextStart =
        DateTime(nextDate.year, nextDate.month, nextDate.day);
    // Compare at UTC midnight so DST changes cannot shorten a month.
    final DateTime startUtc =
        DateTime.utc(firstDay.year, firstDay.month, firstDay.day);
    final DateTime nextUtc =
        DateTime.utc(nextStart.year, nextStart.month, nextStart.day);
    return nextUtc.difference(startUtc).inDays;
  }

  DateTime get lastDay {
    final DateTime date = Jalali(year, month, length).toDateTime();
    return DateTime(date.year, date.month, date.day);
  }

  List<DateTime> get days {
    final DateTime start = firstDay;
    return List<DateTime>.generate(
      length,
      (int index) => DateTime(start.year, start.month, start.day + index),
      growable: false,
    );
  }

  bool contains(DateTime date) {
    final DateTime day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(firstDay) && !day.isAfter(lastDay);
  }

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
