import '../core/payroll_requirements.dart';
import '../data/repository.dart';
import '../models/app_settings.dart';
import '../models/jalali_month.dart';
import '../models/law_parameters.dart';
import '../models/law_version.dart';
import '../models/mission.dart';
import '../models/monthly_adjustment.dart';
import '../models/monthly_calc.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import 'attendance_service.dart';
import 'payroll_service.dart';

/// Glue between the database and the pure [PayrollService].
///
/// Rule selection: the version whose `effective_from` is the latest one on or
/// before the **last day** of the month. A rule added mid-month therefore
/// applies to that month, but a month that was already saved keeps its
/// snapshot and never changes.
class MonthPayrollService {
  MonthPayrollService(this.repository, {PayrollService? payrollService})
      : _payroll = payrollService ?? const PayrollService();

  final Repository repository;
  final PayrollService _payroll;

  /// Inputs needed for a calculation, so the UI can show a rule label.
  Future<PayrollInputs> loadInputs(JalaliMonth month) async {
    final LawVersion? version =
        await repository.lawVersionEffectiveAt(month.lastDay);
    final List<WorkDay> workDays = await repository.workDaysBetween(
      month.firstDay,
      month.lastDay,
    );
    final List<Mission> missions = await repository.missionsBetween(
      month.firstDay,
      month.lastDay,
    );
    final List<MonthlyAdjustment> adjustments =
        await repository.monthlyAdjustments(month.key);
    final AppSettings settings = await repository.loadSettings();
    final int requiredMinutes =
        await repository.monthlyRequiredMinutesFor(month);
    return PayrollInputs(
      month: month,
      lawVersion: version,
      workDays: workDays,
      missions: missions,
      settings: settings,
      adjustments: adjustments,
      monthlyRequiredMinutes: requiredMinutes,
    );
  }

  /// Computes without saving. Side-effect free.
  Future<PayrollResult> calculate(JalaliMonth month) async {
    final PayrollInputs inputs = await loadInputs(month);
    return compute(inputs);
  }

  PayrollResult compute(PayrollInputs inputs) {
    final LawVersion? version = inputs.lawVersion;
    final LawParameters parameters =
        version?.parameters ?? LawParameters.initial();
    final AppSettings settings = inputs.settings;
    final int monthlyRequired = inputs.monthlyRequiredMinutes;
    final MonthRequirement requirement = deriveMonthRequirement(
      month: inputs.month,
      workDays: inputs.workDays,
      monthlyRequiredMinutes: monthlyRequired,
    );
    final AttendanceMonth month = AttendanceMonth.fromDays(
      inputs.workDays,
      settings: settings,
      dailyRequiredMinutes: requirement.dailyRequiredMinutes,
      monthlyRequiredMinutes: monthlyRequired,
      month: inputs.month,
    );

    return _payroll.calculate(
      month: inputs.month,
      parameters: parameters,
      workDays: month.engineDays,
      missions: inputs.missions,
      ruleVersionLabel: version?.label ?? 'پیش‌فرض داخلی',
      computedAt: DateTime.now(),
      overtimeMinutes: month.breakdown.minutesFor(settings.overtimeBasis),
      dailyBasisOvertimeMinutes: month.breakdown.dailyBasisMinutes,
      monthlyBasisOvertimeMinutes: month.breakdown.monthlyBasisMinutes,
      overtimeBasis: settings.overtimeBasis.name,
      monthlyRequiredMinutes: monthlyRequired,
      workingDaysCount: requirement.workingDaysCount,
      dailyRequiredMinutes: requirement.dailyRequiredMinutes,
      overtimeMode: settings.overtimeMode.value,
      fixedOvertimeHourlyRate: settings.fixedOvertimeHourlyRate,
      isMarried: settings.isMarried,
      adjustments: inputs.adjustments,
    );
  }

  /// Computes and stores the snapshot. This is the only write path for a
  /// saved month, so reprinting later always returns [PayrollResult] values.
  Future<MonthlyCalc> calculateAndSave(JalaliMonth month) async {
    final PayrollInputs inputs = await loadInputs(month);
    final LawVersion? version = inputs.lawVersion;
    final PayrollResult result = compute(inputs);
    final MonthlyCalc calc = MonthlyCalc(
      monthKey: month.key,
      monthStart: month.firstDay,
      lawVersionId: version?.id ?? 0,
      lawVersionLabel: version?.label ?? 'پیش‌فرض داخلی',
      parameters: version?.parameters ?? LawParameters.initial(),
      result: result,
      computedAt: result.computedAt,
    );
    await repository.saveMonthlyCalc(calc);
    return calc;
  }

  Future<MonthlyCalc?> saved(JalaliMonth month) =>
      repository.monthlyCalc(month.key);
}

/// Everything the engine needs, loaded together.
class PayrollInputs {
  const PayrollInputs({
    required this.month,
    required this.lawVersion,
    required this.workDays,
    required this.missions,
    this.settings = const AppSettings(),
    this.adjustments = const <MonthlyAdjustment>[],
    this.monthlyRequiredMinutes = fallbackMonthlyRequiredMinutes,
  });

  final JalaliMonth month;
  final LawVersion? lawVersion;
  final List<WorkDay> workDays;
  final List<Mission> missions;
  final AppSettings settings;
  final List<MonthlyAdjustment> adjustments;
  final int monthlyRequiredMinutes;

  LawParameters get parameters =>
      lawVersion?.parameters ?? LawParameters.initial();
}

/// Turns the stored rows of one month into payroll input.
///
/// * A row with clock-in and clock-out is an attendance row: its worked minutes
///   come from the times, and its regular hours are capped at the daily
///   requirement.
/// * Any other row is a manual row and keeps its typed hours and minutes.
/// * Overtime comes from the selected basis (daily or monthly) as one total, so
///   the engine never sees two different values.
class AttendanceMonth {
  const AttendanceMonth({
    required this.engineDays,
    required this.breakdown,
    required this.attendanceDayCount,
    required this.manualDayCount,
  });

  /// Rows for [PayrollService]: overtime is removed and passed as one total.
  final List<WorkDay> engineDays;
  final OvertimeBreakdown breakdown;
  final int attendanceDayCount;
  final int manualDayCount;

  factory AttendanceMonth.fromDays(
    List<WorkDay> days, {
    required AppSettings settings,
    int? dailyRequiredMinutes,
    int? monthlyRequiredMinutes,
    JalaliMonth? month,
  }) {
    final int dailyRequired =
        dailyRequiredMinutes ?? settings.dailyRequiredMinutes;
    final int monthlyRequired =
        monthlyRequiredMinutes ?? settings.monthlyRequiredMinutes;
    final Set<String> holidays = holidayDateKeys(days);
    final List<int> attendanceWorked = <int>[];
    final List<int> attendanceDailyWorked = <int>[];
    int manualWorked = 0;
    int manualOvertime = 0;
    int attendanceDays = 0;
    int manualDays = 0;
    final List<WorkDay> engineDays = <WorkDay>[];

    for (final WorkDay day in days) {
      final AttendanceDay? attendance =
          day.attendance(fallbackBreakMinutes: settings.defaultBreakMinutes);
      if (attendance == null) {
        manualDays += 1;
        manualOvertime += day.overtimeMinutes;
        manualWorked +=
            (day.regularHours * 60).round() + day.overtimeMinutes;
        engineDays.add(day.copyWith(overtimeMinutes: 0));
        continue;
      }
      attendanceDays += 1;
      attendanceWorked.add(attendance.workedMinutes);
      if (month == null || isWorkingDay(day.date, holidays)) {
        attendanceDailyWorked.add(attendance.workedMinutes);
      }
      engineDays.add(
        day.copyWith(
          regularHours: attendance.regularMinutes(dailyRequired) / 60,
          overtimeMinutes: 0,
          // Keep the effective break on the engine row so shift work can use
          // the full interval sum minus break without losing the default.
          breakMinutes: day.breakMinutes ?? settings.defaultBreakMinutes,
        ),
      );
    }

    return AttendanceMonth(
      engineDays: engineDays,
      breakdown: OvertimeBreakdown.compute(
        attendanceWorkedMinutes: attendanceWorked,
        dailyBasisWorkedMinutes: attendanceDailyWorked,
        manualWorkedMinutes: manualWorked,
        manualOvertimeMinutes: manualOvertime,
        dailyRequiredMinutes: dailyRequired,
        monthlyRequiredMinutes: monthlyRequired,
      ),
      attendanceDayCount: attendanceDays,
      manualDayCount: manualDays,
    );
  }
}
