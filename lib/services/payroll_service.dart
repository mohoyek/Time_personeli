import '../core/format.dart';
import '../core/leave_balance.dart';
import '../models/jalali_month.dart';
import '../models/law_parameters.dart';
import '../models/mission.dart';
import '../models/monthly_adjustment.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import 'attendance_service.dart';

/// Pure payroll engine.
///
/// This class has no database, Flutter or file access. Its only inputs are a
/// rule snapshot, the work days and the missions of one Jalali month. That
/// keeps it testable and lets phase 2 (payslip) reuse it unchanged.
///
/// All formulas read their constants from [LawParameters]. The layout is:
///
/// * dailyRate  = baseSalary / dailyDivisor
/// * hourlyRate = dailyRate / standardDailyHours
/// * overtime   = (overtimeMinutes / 60) * hourlyRate * overtimeMultiplier
///
/// Overtime enters as whole minutes (`WorkDay.overtimeMinutes`) and is only
/// converted to hours here; the multiplier and the pricing stay unchanged.
/// * night      = nightHours * hourlyRate * nightShiftExtraRate (legacy)
/// * shift work = workedHours * hourlyRate * shiftWork*Rate (fraction)
///   Worked hours are manual regular hours, or the interval sum minus break
///   for a floating day. Shift work enters gross and the insurance/tax base
///   the same way as the legacy night shift allowance.
/// * holiday    = holidayRegularHours * hourlyRate * holidayExtraRate
/// * mission    = missionDays * per-day allowance
/// * insurance  = (gross - mission pay) * rate, capped when a ceiling is set
/// * tax        = progressive brackets on (gross - insurance - exemption)
class PayrollService {
  const PayrollService();

  PayrollResult calculate({
    required JalaliMonth month,
    required LawParameters parameters,
    required List<WorkDay> workDays,
    required List<Mission> missions,
    required String ruleVersionLabel,
    DateTime? computedAt,

    /// Total overtime of the month in minutes. When null, the day rows decide
    /// it. The caller uses this for the daily/monthly overtime basis; the
    /// pricing formula stays the same either way.
    int? overtimeMinutes,
    int? dailyBasisOvertimeMinutes,
    int? monthlyBasisOvertimeMinutes,
    String overtimeBasis = 'daily',

    /// Per-month required hours snapshot fields.
    int monthlyRequiredMinutes = 0,
    int workingDaysCount = 0,
    int dailyRequiredMinutes = 0,

    /// Overtime pricing: 'law' (rule-based) or 'fixed_hourly' (fixed rate).
    /// A saved month passes the values stored in its snapshot.
    String overtimeMode = 'law',
    int fixedOvertimeHourlyRate = 0,

    /// «متأهل» setting. The allowance itself and its flags come from the rule
    /// snapshot in [parameters].
    bool isMarried = false,

    /// Custom benefits and deductions of this month. They are copied into the
    /// result so the snapshot keeps them.
    List<MonthlyAdjustment> adjustments = const <MonthlyAdjustment>[],
  }) {
    final List<WorkDay> days = workDays
        .where((WorkDay d) => month.contains(d.date))
        .toList(growable: false);

    // --- Hour totals -----------------------------------------------------
    double regularHours = 0;
    int dayOvertimeMinutes = 0;
    double nightHours = 0;
    double holidayRegularHours = 0;
    int workedDays = 0;
    int paidLeaveDays = 0;
    int unpaidLeaveDays = 0;
    double shiftWorkMorningHours = 0;
    double shiftWorkEveningHours = 0;
    double shiftWorkNightHours = 0;
    final List<ShiftWorkDayRecord> shiftWorkDays = <ShiftWorkDayRecord>[];

    for (final WorkDay day in days) {
      regularHours += day.regularHours;
      dayOvertimeMinutes += day.overtimeMinutes;
      nightHours += day.nightHours;
      if (day.regularHours > 0 || day.overtimeMinutes > 0) workedDays += 1;
      if (day.isHoliday) holidayRegularHours += day.regularHours;

      if (parameters.shiftWorkEnabled &&
          day.shiftType != null &&
          day.shiftType != ShiftType.none) {
        shiftWorkDays.add(
          ShiftWorkDayRecord(
            date: dateKey(day.date),
            shiftType: day.shiftType!.name,
          ),
        );
        final double baseHours = day.isAttendance
            ? day.displayWorkedMinutes(fallbackBreakMinutes: 0) / 60.0
            : day.regularHours;
        switch (day.shiftType!) {
          case ShiftType.morning:
            shiftWorkMorningHours += baseHours;
            break;
          case ShiftType.evening:
            shiftWorkEveningHours += baseHours;
            break;
          case ShiftType.night:
            shiftWorkNightHours += baseHours;
            break;
          case ShiftType.none:
            break;
        }
      }

      final bool onMission = _isOnMission(day, missions);
      if (onMission) continue;
      if (day.leaveType == LeaveType.paid || day.leaveType == LeaveType.sick) {
        paidLeaveDays += 1;
      } else if (leaveReducesPay(day.leaveType)) {
        unpaidLeaveDays += 1;
      }
    }

    // --- Rates -----------------------------------------------------------
    final int divisor = parameters.dailyDivisor > 0 ? parameters.dailyDivisor : 30;
    final double standardHours = parameters.standardDailyHours > 0
        ? parameters.standardDailyHours
        : 7.33;
    final double dailyRate = parameters.baseMonthlySalaryRial / divisor;
    final double hourlyRate = dailyRate / standardHours;

    // --- Mission days (clipped to this month) ---------------------------
    final Set<String> missionDateKeys = <String>{};
    int missionDays = 0;
    double missionPay = 0;
    final int fallbackAllowance = parameters.missionAllowancePerDayRial;

    for (final Mission mission in missions) {
      for (final DateTime day in month.days) {
        if (!mission.covers(day)) continue;
        final String key = dateKey(day);
        if (!missionDateKeys.add(key)) continue;
        missionDays += 1;
        missionPay += (mission.allowancePerDayRial ?? fallbackAllowance).toDouble();
      }
    }

    // Days linked to a mission id without a stored mission record still count.
    for (final WorkDay day in days) {
      if (day.missionId == null) continue;
      final String key = dateKey(day.date);
      if (!missionDateKeys.add(key)) continue;
      missionDays += 1;
      missionPay += fallbackAllowance;
    }

    // --- Earnings --------------------------------------------------------
    final int baseSalary = parameters.baseMonthlySalaryRial;
    final int seniorityPay =
        (baseSalary * parameters.seniorityAnnualRate * parameters.seniorityYears)
            .round();
    final int effectiveOvertimeMinutes = overtimeMinutes ?? dayOvertimeMinutes;
    final double overtimeHours = effectiveOvertimeMinutes / 60;
    final int overtimePay = _computeOvertimePay(
      effectiveOvertimeMinutes,
      parameters,
      overtimeMode,
      fixedOvertimeHourlyRate,
    );
    final int nightShiftPay =
        (nightHours * hourlyRate * parameters.nightShiftExtraRate).round();
    final int shiftWorkMorningPay = parameters.shiftWorkEnabled
        ? (shiftWorkMorningHours *
                hourlyRate *
                parameters.shiftWorkMorningRate)
            .round()
        : 0;
    final int shiftWorkEveningPay = parameters.shiftWorkEnabled
        ? (shiftWorkEveningHours *
                hourlyRate *
                parameters.shiftWorkEveningRate)
            .round()
        : 0;
    final int shiftWorkNightPay = parameters.shiftWorkEnabled
        ? (shiftWorkNightHours *
                hourlyRate *
                parameters.shiftWorkNightRate)
            .round()
        : 0;
    final int shiftWorkPay =
        shiftWorkMorningPay + shiftWorkEveningPay + shiftWorkNightPay;
    final double shiftWorkHours = shiftWorkMorningHours +
        shiftWorkEveningHours +
        shiftWorkNightHours;
    final int holidayPay =
        (holidayRegularHours * hourlyRate * parameters.holidayExtraRate).round();

    final int missionPayRounded = missionPay.round();
    final int marriagePay = isMarried && parameters.marriageAllowanceRial > 0
        ? parameters.marriageAllowanceRial
        : 0;

    // Fixed benefits: applied only when the name is non-empty and the amount
    // is above 0. Insurance and tax follow each benefit's own flags.
    final List<PayrollLine> fixedBenefits = <PayrollLine>[];
    int fixedBenefitsTotal = 0;
    int fixedBenefitsInsurable = 0;
    int fixedBenefitsTaxable = 0;
    void addFixedBenefit(
      String key,
      String name,
      int amountRial,
      bool insurable,
      bool taxable,
    ) {
      final String cleanName = name.trim();
      if (amountRial <= 0 || cleanName.isEmpty) return;
      fixedBenefits.add(
        PayrollLine(key: key, label: cleanName, amountRial: amountRial),
      );
      fixedBenefitsTotal += amountRial;
      if (insurable) fixedBenefitsInsurable += amountRial;
      if (taxable) fixedBenefitsTaxable += amountRial;
    }

    addFixedBenefit(
      'fixedBenefit1',
      parameters.fixedBenefit1Name,
      parameters.fixedBenefit1AmountRial,
      parameters.fixedBenefit1Insurable,
      parameters.fixedBenefit1Taxable,
    );
    addFixedBenefit(
      'fixedBenefit2',
      parameters.fixedBenefit2Name,
      parameters.fixedBenefit2AmountRial,
      parameters.fixedBenefit2Insurable,
      parameters.fixedBenefit2Taxable,
    );

    // Custom monthly adjustments. A benefit adds to gross and follows its own
    // insurance/tax flags. A deduction is only taken from net pay after tax.
    int customBenefitsTotal = 0;
    int customBenefitsInsurable = 0;
    int customBenefitsTaxable = 0;
    int customDeductions = 0;
    for (final MonthlyAdjustment entry in adjustments) {
      final String cleanName = entry.name.trim();
      if (cleanName.isEmpty || entry.amountRial <= 0) continue;
      if (entry.kind == AdjustmentKind.deduction) {
        customDeductions += entry.amountRial;
        continue;
      }
      customBenefitsTotal += entry.amountRial;
      if (entry.insurable) customBenefitsInsurable += entry.amountRial;
      if (entry.taxable) customBenefitsTaxable += entry.amountRial;
    }

    final int grossEarnings = baseSalary +
        seniorityPay +
        parameters.housingAllowanceRial +
        parameters.foodAllowanceRial +
        marriagePay +
        fixedBenefitsTotal +
        customBenefitsTotal +
        overtimePay +
        nightShiftPay +
        shiftWorkPay +
        holidayPay +
        missionPayRounded;

    // --- Unpaid leave ----------------------------------------------------
    // Daily wage source: the rule's monthly base salary divided by its daily
    // divisor (30 by default). Unpaid leave pay is not earned, so the same
    // amount is removed from the gross used for insurance and tax bases
    // (clamped at >= 0). It is displayed once as a deduction line so the
    // payslip rows still sum to the totals and net = gross - deductions.
    final int unpaidDeduction = parameters.deductUnpaidLeave
        ? (unpaidLeaveDays * dailyRate).round()
        : 0;
    final int grossAfterUnpaid = grossEarnings - unpaidDeduction;

    // --- Insurance -------------------------------------------------------
    // Mission allowance is not insurance-bearing by default.
    final int nonInsurableEarnings = missionPayRounded +
        (parameters.marriageAllowanceInsurable ? 0 : marriagePay) +
        (fixedBenefitsTotal - fixedBenefitsInsurable) +
        (customBenefitsTotal - customBenefitsInsurable);
    final int rawInsuranceBase = grossAfterUnpaid - nonInsurableEarnings;
    final int insuranceBase = parameters.insuranceCeilingRial > 0 &&
            rawInsuranceBase > parameters.insuranceCeilingRial
        ? parameters.insuranceCeilingRial
        : (rawInsuranceBase < 0 ? 0 : rawInsuranceBase);
    final int insuranceEmployee =
        (insuranceBase * parameters.employeeInsuranceRate).round();
    final int insuranceEmployer =
        (insuranceBase * parameters.employerInsuranceRate).round();

    // --- Tax -------------------------------------------------------------
    final int nonTaxableEarnings =
        (parameters.marriageAllowanceTaxable ? 0 : marriagePay) +
            (fixedBenefitsTotal - fixedBenefitsTaxable) +
            (customBenefitsTotal - customBenefitsTaxable);
    final int taxableBeforeExemption =
        grossAfterUnpaid - nonTaxableEarnings - insuranceEmployee;
    final int taxable = (taxableBeforeExemption -
            parameters.taxExemptionMonthlyRial) <
        0
        ? 0
        : taxableBeforeExemption - parameters.taxExemptionMonthlyRial;
    final int tax = _progressiveTax(taxable, parameters.taxBrackets);

    // --- Net -------------------------------------------------------------
    final int totalDeductions =
        insuranceEmployee + tax + unpaidDeduction + customDeductions;
    final int netPay = grossEarnings - totalDeductions;

    return PayrollResult(
      monthKey: month.key,
      ruleVersionLabel: ruleVersionLabel,
      computedAt: computedAt ?? DateTime.now(),
      workedDays: workedDays,
      missionDays: missionDays,
      paidLeaveDays: paidLeaveDays,
      unpaidLeaveDays: unpaidLeaveDays,
      regularHours: _round2(regularHours),
      overtimeMinutes: effectiveOvertimeMinutes,
      dailyBasisOvertimeMinutes:
          dailyBasisOvertimeMinutes ?? effectiveOvertimeMinutes,
      monthlyBasisOvertimeMinutes:
          monthlyBasisOvertimeMinutes ?? effectiveOvertimeMinutes,
      overtimeBasis: overtimeBasis,
      monthlyRequiredMinutes: monthlyRequiredMinutes,
      workingDaysCount: workingDaysCount,
      dailyRequiredMinutes: dailyRequiredMinutes,
      overtimeMode: overtimeMode == OvertimeMode.fixedHourly.value
          ? OvertimeMode.fixedHourly.value
          : OvertimeMode.law.value,
      fixedOvertimeHourlyRateRial: fixedOvertimeHourlyRate,
      isMarried: isMarried,
      marriageAllowanceRial: marriagePay,
      marriageAllowanceInsurable: parameters.marriageAllowanceInsurable,
      marriageAllowanceTaxable: parameters.marriageAllowanceTaxable,
      fixedBenefits: fixedBenefits,
      adjustments: List<MonthlyAdjustment>.unmodifiable(adjustments),
      customDeductionsRial: customDeductions,
      shiftWorkEnabled: parameters.shiftWorkEnabled,
      shiftWorkMorningRate: parameters.shiftWorkMorningRate,
      shiftWorkEveningRate: parameters.shiftWorkEveningRate,
      shiftWorkNightRate: parameters.shiftWorkNightRate,
      shiftWorkHours: _round2(shiftWorkHours),
      shiftWorkMorningHours: _round2(shiftWorkMorningHours),
      shiftWorkEveningHours: _round2(shiftWorkEveningHours),
      shiftWorkNightHours: _round2(shiftWorkNightHours),
      shiftWorkPayRial: shiftWorkPay,
      shiftWorkMorningPayRial: shiftWorkMorningPay,
      shiftWorkEveningPayRial: shiftWorkEveningPay,
      shiftWorkNightPayRial: shiftWorkNightPay,
      shiftWorkDays: List<ShiftWorkDayRecord>.unmodifiable(shiftWorkDays),
      overtimeHours: _round2(overtimeHours),
      nightHours: _round2(nightHours),
      holidayHours: _round2(holidayRegularHours),
      dailyRateRial: dailyRate.round(),
      hourlyRateRial: hourlyRate.round(),
      baseSalaryRial: baseSalary,
      seniorityPayRial: seniorityPay,
      housingAllowanceRial: parameters.housingAllowanceRial,
      foodAllowanceRial: parameters.foodAllowanceRial,
      overtimePayRial: overtimePay,
      nightShiftPayRial: nightShiftPay,
      holidayPayRial: holidayPay,
      missionPayRial: missionPayRounded,
      otherEarningsRial: 0,
      grossEarningsRial: grossEarnings,
      insuranceEmployeeRial: insuranceEmployee,
      insuranceEmployerRial: insuranceEmployer,
      insuranceBaseRial: insuranceBase,
      taxableIncomeRial: taxable,
      taxRial: tax,
      unpaidLeaveDeductionRial: unpaidDeduction,
      otherDeductionsRial: 0,
      netPayRial: netPay,
    );
  }

  /// Overtime pay in rial.
  ///
  /// * `law`: hours × hourly rate × overtime multiplier (unchanged).
  /// * `fixed_hourly`: hours × [fixedOvertimeHourlyRateRial], independent of
  ///   the base salary.
  ///
  /// The mode and the rate come from the month's snapshot, never from the
  /// current settings.
  int _computeOvertimePay(
    int minutes,
    LawParameters rules,
    String overtimeMode,
    int fixedOvertimeHourlyRateRial,
  ) {
    final double hours = minutes / 60;
    if (overtimeMode == OvertimeMode.fixedHourly.value) {
      return (hours * fixedOvertimeHourlyRateRial).round();
    }
    final int divisor = rules.dailyDivisor > 0 ? rules.dailyDivisor : 30;
    final double standardHours =
        rules.standardDailyHours > 0 ? rules.standardDailyHours : 7.33;
    final double hourlyRate =
        (rules.baseMonthlySalaryRial / divisor) / standardHours;
    return (hours * hourlyRate * rules.overtimeMultiplier).round();
  }

  bool _isOnMission(WorkDay day, List<Mission> missions) {
    if (day.missionId != null) return true;
    for (final Mission mission in missions) {
      if (mission.covers(day.date)) return true;
    }
    return false;
  }

  /// Applies the brackets in order. The last bracket usually has no upper
  /// bound. Brackets are sorted by `upToRial` (null last) for safety.
  int _progressiveTax(int taxable, List<TaxBracket> brackets) {
    if (taxable <= 0 || brackets.isEmpty) return 0;
    final List<TaxBracket> sorted = List<TaxBracket>.from(brackets)
      ..sort((TaxBracket a, TaxBracket b) {
        if (a.upToRial == null) return 1;
        if (b.upToRial == null) return -1;
        return a.upToRial!.compareTo(b.upToRial!);
      });
    double tax = 0;
    int lower = 0;
    for (final TaxBracket bracket in sorted) {
      final int upper = bracket.upToRial ?? taxable;
      if (taxable <= lower) break;
      final int slice = (upper < taxable ? upper : taxable) - lower;
      if (slice > 0) tax += slice * bracket.rate;
      lower = upper;
      if (bracket.upToRial == null) break;
    }
    return tax.round();
  }

  double _round2(double value) => (value * 100).roundToDouble() / 100;
}
