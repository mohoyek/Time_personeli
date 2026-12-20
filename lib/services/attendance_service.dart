/// Pure attendance helpers: clock times in, worked minutes out.
///
/// No database, no Flutter, no wall clock. The UI and the payroll glue both
/// call these functions, so the numbers cannot drift apart.
library;

import '../core/format.dart';

/// Work entry mode of the app.
enum WorkEntryMode { manual, attendance }

/// Which overtime rule the payroll uses.
enum OvertimeBasis { daily, monthly }

/// How overtime pay is calculated.
///
/// * [law]: the rule version sets the price — hours × hourly rate × multiplier.
/// * [fixedHourly]: a fixed rial amount per overtime hour, independent of the
///   base salary.
///
/// [value] is stored in the settings table and in the monthly snapshot, so a
/// saved month keeps the mode it was calculated with.
enum OvertimeMode {
  law('law', 'قانون کار'),
  fixedHourly('fixed_hourly', 'ثابت ساعتی');

  const OvertimeMode(this.value, this.label);

  final String value;
  final String label;

  static OvertimeMode fromValue(String? value) {
    for (final OvertimeMode mode in OvertimeMode.values) {
      if (mode.value == value) return mode;
    }
    return OvertimeMode.law;
  }
}

/// Persian label of a stored overtime mode value (for example in a snapshot).
String overtimeModeLabel(String? value) =>
    OvertimeMode.fromValue(value).label;

/// One day of clock-in / clock-out times.
class AttendanceDay {
  const AttendanceDay({
    required this.clockInMinutes,
    required this.clockOutMinutes,
    required this.breakMinutes,
  });

  /// Minutes from midnight (0..1439).
  final int clockInMinutes;
  final int clockOutMinutes;
  final int breakMinutes;

  /// True when clock-out is before clock-in, which means the shift ran past
  /// midnight.
  bool get isOvernight => clockOutMinutes < clockInMinutes;

  /// Clock-out minus clock-in in minutes, plus a full day for a night shift.
  int get rawMinutes {
    final int raw = clockOutMinutes - clockInMinutes;
    return raw < 0 ? raw + 1440 : raw;
  }

  /// Paid minutes of the day, never below zero.
  int get workedMinutes {
    final int worked = rawMinutes - breakMinutes;
    return worked < 0 ? 0 : worked;
  }

  bool get hasSameTime => clockInMinutes == clockOutMinutes;

  /// A value that is probably a typo: both times equal, or more than 16 hours
  /// of work. The app warns but still lets the user save.
  bool get looksWrong => hasSameTime || workedMinutes > 16 * 60;

  /// Regular minutes of the day under a daily requirement.
  int regularMinutes(int dailyRequiredMinutes) {
    final int required = dailyRequiredMinutes <= 0 ? 0 : dailyRequiredMinutes;
    return workedMinutes < required ? workedMinutes : required;
  }

  /// Extra minutes above the daily requirement.
  int overtimeMinutesForDailyBasis(int dailyRequiredMinutes) {
    final int required = dailyRequiredMinutes <= 0 ? 0 : dailyRequiredMinutes;
    final int extra = workedMinutes - required;
    return extra > 0 ? extra : 0;
  }
}

/// Largest daily required time the settings form accepts, in hours.
const double maxDailyRequiredHours = 24;

/// Largest monthly required time the settings form accepts, in hours.
const double maxMonthlyRequiredHours = 300;

/// Reads hours typed in the settings form into stored minutes.
///
/// 8 -> 480, 7.5 -> 450. Null when the text is not a valid non-negative
/// number. Storage stays in minutes; only the input unit changed.
int? requiredMinutesFromHoursText(String text) {
  final num? hours = parseNumber(text);
  if (hours == null || hours < 0) return null;
  return (hours * 60).round();
}

/// Text shown in the hours field for a stored minute value (480 -> «۸»).
String requiredHoursText(int minutes) =>
    formatNumber(minutes / 60, decimals: 2);

/// Persian error for the daily required-hours field, or null when it is valid.
String? dailyRequiredHoursError(String text) {
  final num? hours = parseNumber(text);
  if (hours == null || hours < 0) return 'موظفی روزانه را درست وارد کنید.';
  if (hours > maxDailyRequiredHours) {
    return 'موظفی روزانه نباید بیشتر از ۲۴ ساعت باشد.';
  }
  return null;
}

/// Persian error for the monthly required-hours field, or null when valid.
String? monthlyRequiredHoursError(String text) {
  final num? hours = parseNumber(text);
  if (hours == null || hours < 0) return 'موظفی ماهانه را درست وارد کنید.';
  if (hours > maxMonthlyRequiredHours) {
    return 'موظفی ماهانه نباید بیشتر از ۳۰۰ ساعت باشد.';
  }
  return null;
}

/// Overtime of one month under both rules.
class OvertimeBreakdown {
  const OvertimeBreakdown({
    required this.workedMinutes,
    required this.dailyBasisMinutes,
    required this.monthlyBasisMinutes,
  });

  /// Total worked minutes of the month (manual days count their regular and
  /// overtime minutes).
  final int workedMinutes;

  /// Sum of each day's minutes above the daily requirement.
  final int dailyBasisMinutes;

  /// Everything above the monthly requirement.
  final int monthlyBasisMinutes;

  int minutesFor(OvertimeBasis basis) =>
      basis == OvertimeBasis.monthly ? monthlyBasisMinutes : dailyBasisMinutes;

  /// Builds the breakdown of a month.
  ///
  /// [attendanceDays] holds the worked minutes of the days that were entered
  /// with clock times. [manualWorkedMinutes] and [manualOvertimeMinutes] come
  /// from rows that were typed as hours, so they keep their own overtime.
  factory OvertimeBreakdown.compute({
    required List<int> attendanceWorkedMinutes,
    List<int>? dailyBasisWorkedMinutes,
    required int manualWorkedMinutes,
    required int manualOvertimeMinutes,
    required int dailyRequiredMinutes,
    required int monthlyRequiredMinutes,
  }) {
    final int attendanceWorked = attendanceWorkedMinutes.fold<int>(
      0,
      (int sum, int value) => sum + value,
    );

    final int dailyRequired =
        dailyRequiredMinutes <= 0 ? 0 : dailyRequiredMinutes;
    int attendanceDailyOvertime = 0;
    for (final int worked
        in dailyBasisWorkedMinutes ?? attendanceWorkedMinutes) {
      final int extra = worked - dailyRequired;
      if (extra > 0) attendanceDailyOvertime += extra;
    }

    final int monthlyRequired =
        monthlyRequiredMinutes <= 0 ? 0 : monthlyRequiredMinutes;
    final int attendanceMonthlyOvertime = attendanceWorked - monthlyRequired;

    return OvertimeBreakdown(
      workedMinutes: attendanceWorked + manualWorkedMinutes,
      dailyBasisMinutes: attendanceDailyOvertime + manualOvertimeMinutes,
      monthlyBasisMinutes: (attendanceMonthlyOvertime > 0
              ? attendanceMonthlyOvertime
              : 0) +
          manualOvertimeMinutes,
    );
  }
}
