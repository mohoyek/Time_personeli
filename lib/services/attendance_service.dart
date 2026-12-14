/// Pure attendance helpers: clock times in, worked minutes out.
///
/// No database, no Flutter, no wall clock. The UI and the payroll glue both
/// call these functions, so the numbers cannot drift apart.
library;

/// Work entry mode of the app.
enum WorkEntryMode { manual, attendance }

/// Which overtime rule the payroll uses.
enum OvertimeBasis { daily, monthly }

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
    for (final int worked in attendanceWorkedMinutes) {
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
