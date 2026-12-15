import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/core/labels.dart';
import 'package:time_personeli/models/jalali_month.dart';

/// The day-sheet header shows two lines for the same day. These tests pin the
/// Jalali formatters at month and year boundaries so the day can never be 0
/// and the weekday always matches the Gregorian day behind the Jalali date.
void main() {
  String dayNumber(DateTime date) {
    final List<String> parts = toLatinDigits(formatDate(date)).split('/');
    return parts[2];
  }

  test('first day of a Jalali month formats as day 1 with its weekday', () {
    // 1 Farvardin 1404 is 2025-03-21, a Friday.
    final DateTime first = Jalali(1404, 1, 1).toDateTime();
    expect(formatDateLong(first), '۱ فروردین ۱۴۰۴');
    expect(formatDate(first), '۱۴۰۴/۰۱/۰۱');
    expect(formatWeekday(first), 'جمعه');
    expect(dayNumber(first), '01');
  });

  test('last day of a non-leap Jalali month formats correctly', () {
    // 1404 is not a leap year, so Esfand has 29 days.
    expect(JalaliMonth(1404, 12).length, 29);
    final DateTime last = Jalali(1404, 12, 29).toDateTime();
    expect(formatDateLong(last), '۲۹ اسفند ۱۴۰۴');
    expect(formatDate(last), '۱۴۰۴/۱۲/۲۹');
    expect(formatWeekday(last), 'جمعه');
    expect(dayNumber(last), '29');
  });

  test('leap year Esfand 30 formats as day 30, not 0', () {
    // 1403 is a leap year: 30 Esfand 1403 is 2025-03-20, a Thursday.
    expect(JalaliMonth(1403, 12).length, 30);
    final DateTime leapDay = Jalali(1403, 12, 30).toDateTime();
    expect(formatDateLong(leapDay), '۳۰ اسفند ۱۴۰۳');
    expect(formatDate(leapDay), '۱۴۰۳/۱۲/۳۰');
    expect(formatWeekday(leapDay), 'پنجشنبه');
    expect(dayNumber(leapDay), '30');
    // The next day rolls over to Nowruz 1404.
    expect(formatDateLong(Jalali(1404, 1, 1).toDateTime()), '۱ فروردین ۱۴۰۴');
  });

  test('both header lines use the same Jalali date for every day', () {
    for (final int year in <int>[1403, 1404]) {
      for (int month = 1; month <= 12; month++) {
        final JalaliMonth jalaliMonth = JalaliMonth(year, month);
        for (final DateTime date in jalaliMonth.days) {
          final List<String> parts =
              toLatinDigits(formatDate(date)).split('/');
          final int yearPart = int.parse(parts[0]);
          final int monthPart = int.parse(parts[1]);
          final String dayPart = parts[2];
          expect(dayPart, isNot('00'));
          final String long = toLatinDigits(formatDateLong(date));
          final String expectedLong =
              '${int.parse(dayPart)} ${jalaliMonthNames[monthPart - 1]} $yearPart';
          expect(long, expectedLong,
              reason: 'long and numeric dates must agree for $date');
          expect(formatWeekday(date), isNotEmpty);
        }
      }
    }
  });

  test('a date with a time or UTC flag keeps its calendar day', () {
    final DateTime plain = DateTime(2025, 3, 21);
    final DateTime withTime = DateTime(2025, 3, 21, 23, 59);
    final DateTime utc = DateTime.utc(2025, 3, 21);
    expect(formatDateLong(withTime), formatDateLong(plain));
    expect(formatDate(utc), formatDate(plain));
    expect(formatDateLong(utc), '۱ فروردین ۱۴۰۴');
  });
}
