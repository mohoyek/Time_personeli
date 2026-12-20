import '../models/jalali_month.dart';
import '../models/work_day.dart';
import 'format.dart';

/// Fallback monthly required time (176 hours) when no value is saved yet.
const int fallbackMonthlyRequiredMinutes = 10560;

/// Fallback divisor when a month has no working day.
const int fallbackWorkingDays = 30;

/// Settings key that stores the required minutes of one Jalali month.
String monthlyRequiredSettingKey(JalaliMonth month) =>
    'monthly_required_minutes_${month.key}';

/// True for Friday in the Persian week (index 6).
bool isFriday(DateTime date) => persianWeekdayIndex(date) == 6;

Set<String> holidayDateKeys(List<WorkDay> workDays) => <String>{
      for (final WorkDay day in workDays)
        if (day.isHoliday) dateKey(day.date),
    };

/// A day counts as a working day when it is not Friday and its work-log row
/// is not marked as a holiday. A Friday marked holiday is excluded once.
bool isWorkingDay(DateTime date, Set<String> holidayKeys) =>
    !isFriday(date) && !holidayKeys.contains(dateKey(date));

/// Working days of [month]: all days minus Fridays minus holiday rows.
int workingDaysInMonth(JalaliMonth month, List<WorkDay> workDays) {
  final Set<String> holidays = holidayDateKeys(workDays);
  int count = 0;
  for (final DateTime day in month.days) {
    if (isWorkingDay(day, holidays)) count += 1;
  }
  return count;
}

/// Derived requirement numbers of one month.
class MonthRequirement {
  const MonthRequirement({
    required this.workingDaysCount,
    required this.dailyRequiredMinutes,
    required this.usedFallback,
  });

  /// Computed working days of the month (0 when none were found).
  final int workingDaysCount;

  /// `round(monthly / workingDays)`, or `round(monthly / 30)` on fallback.
  final int dailyRequiredMinutes;

  /// True when working days was 0 and 30 days were used instead.
  final bool usedFallback;
}

/// Derives the daily required minutes of a month from its monthly required
/// minutes and its working days. When no working day exists, 30 days are used
/// and [MonthRequirement.usedFallback] is set.
MonthRequirement deriveMonthRequirement({
  required JalaliMonth month,
  required List<WorkDay> workDays,
  required int monthlyRequiredMinutes,
}) {
  final int workingDays = workingDaysInMonth(month, workDays);
  final bool usedFallback = workingDays <= 0;
  final int divisor = usedFallback ? fallbackWorkingDays : workingDays;
  final int monthly =
      monthlyRequiredMinutes < 0 ? 0 : monthlyRequiredMinutes;
  return MonthRequirement(
    workingDaysCount: workingDays,
    dailyRequiredMinutes: (monthly / divisor).round(),
    usedFallback: usedFallback,
  );
}
