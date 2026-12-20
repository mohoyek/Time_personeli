import '../models/work_day.dart';
import 'format.dart';
import 'leave_balance.dart';

/// Used entitled leave days of one Jalali month.
class LeaveMonthUsage {
  const LeaveMonthUsage({required this.month, required this.usedDays});

  /// Jalali month number 1..12.
  final int month;
  final int usedDays;
}

/// Yearly leave report built from work-log rows.
class LeaveYearReport {
  const LeaveYearReport({
    required this.year,
    required this.entitlementDays,
    required this.usedDays,
    required this.remainingDays,
    required this.monthlyUsage,
    required this.sickDays,
    required this.unpaidDays,
  });

  final int year;
  final int entitlementDays;

  /// Entitled paid leave days only. Sick and unpaid leave are excluded.
  final int usedDays;

  /// Entitlement minus used days; can be negative.
  final int remainingDays;

  /// Months with at least one used entitled day.
  final List<LeaveMonthUsage> monthlyUsage;

  /// Informational counts, not part of the balance.
  final int sickDays;
  final int unpaidDays;

  bool get isNegative => remainingDays < 0;
}

/// Builds the leave report for one Jalali [year]. [workDays] may contain
/// rows of other years; they are ignored.
LeaveYearReport buildLeaveReport({
  required int year,
  required int annualLeaveDays,
  required List<WorkDay> workDays,
}) {
  int used = 0;
  int sick = 0;
  int unpaid = 0;
  final List<int> perMonth = List<int>.filled(12, 0);

  for (final WorkDay day in workDays) {
    if (day.leaveType == null) continue;
    final jalali = toJalali(day.date);
    final int jalaliYear = jalali.year;
    if (jalaliYear != year) continue;
    final int month = jalali.month;
    if (leaveCountsTowardAnnualBalance(day.leaveType)) {
      used += 1;
      perMonth[month - 1] += 1;
    } else if (day.leaveType == LeaveType.sick) {
      sick += 1;
    } else if (leaveReducesPay(day.leaveType)) {
      unpaid += 1;
    }
  }

  return LeaveYearReport(
    year: year,
    entitlementDays: annualLeaveDays,
    usedDays: used,
    remainingDays: remainingAnnualLeaveDays(annualLeaveDays, used),
    monthlyUsage: <LeaveMonthUsage>[
      for (int i = 0; i < 12; i++)
        if (perMonth[i] > 0)
          LeaveMonthUsage(month: i + 1, usedDays: perMonth[i]),
    ],
    sickDays: sick,
    unpaidDays: unpaid,
  );
}

/// Years that have any leave data plus [currentYear], newest first.
List<int> leaveYears(
  List<WorkDay> workDays, {
  required int currentYear,
}) {
  final Set<int> years = <int>{currentYear};
  for (final WorkDay day in workDays) {
    if (day.leaveType == null) continue;
    final jalali = toJalali(day.date);
    years.add(jalali.year);
  }
  final List<int> sorted = years.toList();
  sorted.sort((int a, int b) => b.compareTo(a));
  return sorted;
}
