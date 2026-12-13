import '../data/repository.dart';
import '../models/jalali_month.dart';
import '../models/law_parameters.dart';
import '../models/law_version.dart';
import '../models/mission.dart';
import '../models/monthly_calc.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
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
    return PayrollInputs(
      month: month,
      lawVersion: version,
      workDays: workDays,
      missions: missions,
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
    return _payroll.calculate(
      month: inputs.month,
      parameters: parameters,
      workDays: inputs.workDays,
      missions: inputs.missions,
      ruleVersionLabel: version?.label ?? 'پیش‌فرض داخلی',
      computedAt: DateTime.now(),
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
  });

  final JalaliMonth month;
  final LawVersion? lawVersion;
  final List<WorkDay> workDays;
  final List<Mission> missions;

  LawParameters get parameters =>
      lawVersion?.parameters ?? LawParameters.initial();
}
