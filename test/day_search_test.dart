import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/day_search.dart';

void main() {
  final DateTime date = DateTime(2025, 11, 26); // 1404/09/05

  bool matches(
    String query, {
    String note = '',
    String destination = '',
    String leaveLabel = '',
  }) =>
      matchesDaySearch(
        query,
        note: note,
        destination: destination,
        leaveLabel: leaveLabel,
        date: date,
        dayNumber: 5,
      );

  test('empty query matches every day', () {
    expect(matches(''), isTrue);
    expect(matches('   '), isTrue);
  });

  test('note text matches case-insensitively and with Persian letters', () {
    expect(matches('جلسه', note: 'جلسه هیئت مدیره'), isTrue);
    expect(matches('MEETING', note: 'Meeting with team'), isTrue);
    expect(matches('meeting', note: 'Meeting with team'), isTrue);
    // Arabic ي matches Persian ی.
    expect(matches('مدير', note: 'مدیر پروژه'), isTrue);
    // ZWNJ does not break a match.
    expect(matches('اضافه کاری', note: 'اضافه‌کاری امروز'), isTrue);
    expect(matches('ناموجود', note: 'یادداشت دیگر'), isFalse);
  });

  test('mission destination matches', () {
    expect(matches('تهران', destination: 'تهران - دفتر مرکزی'), isTrue);
    expect(matches('شیراز', destination: 'تهران - دفتر مرکزی'), isFalse);
  });

  test('leave type label matches', () {
    expect(matches('استعلاجی', leaveLabel: 'مرخصی استعلاجی'), isTrue);
    expect(matches('بدون حقوق', leaveLabel: 'مرخصی بدون حقوق'), isTrue);
    expect(matches('با حقوق', leaveLabel: 'مرخصی استعلاجی'), isFalse);
  });

  test('Jalali day number and full date string match', () {
    expect(matches('۵'), isTrue);
    expect(matches('5'), isTrue);
    expect(matches('۰۵'), isTrue);
    expect(matches('۱۴۰۴/۰۹/۰۵'), isTrue);
    expect(matches('1404/09/05'), isTrue);
    expect(matches('۵ آذر ۱۴۰۴'), isTrue);
    expect(matches('۶'), isFalse);
  });

  test('normaliseSearchText converts digits and removes ZWNJ', () {
    expect(normaliseSearchText(' ۱۲۳\u200cABC '), '123abc');
  });
}
