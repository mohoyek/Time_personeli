import 'dart:convert';

import '../core/format.dart';
import 'monthly_adjustment.dart';

/// One row of an earnings/deduction breakdown in a payslip.
class PayrollLine {
  const PayrollLine({
    required this.key,
    required this.label,
    required this.amountRial,
  });

  final String key;
  final String label;
  final int amountRial;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'amountRial': amountRial,
      };

  factory PayrollLine.fromJson(Map<String, dynamic> json) => PayrollLine(
        key: (json['key'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        amountRial: (json['amountRial'] as num?)?.round() ?? 0,
      );
}

/// One day's shift-work type stored in the month snapshot.
class ShiftWorkDayRecord {
  const ShiftWorkDayRecord({required this.date, required this.shiftType});

  /// Date key in yyyy-MM-dd form.
  final String date;

  /// `morning`, `evening` or `night`.
  final String shiftType;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': date,
        'shift_type': shiftType,
      };

  factory ShiftWorkDayRecord.fromJson(Map<String, dynamic> json) =>
      ShiftWorkDayRecord(
        date: (json['date'] as String?) ?? '',
        shiftType: (json['shift_type'] as String?) ?? '',
      );
}

/// The immutable result of a payroll calculation for one Jalali month.
///
/// It is stored verbatim in `monthly_calcs.result` so an old payslip always
/// reprints the same numbers, even after the rules change.
///
/// All money values are rial. The payslip fields required in phase 2 are all
/// present here (base, benefits, overtime, mission, insurance, tax, net pay).
class PayrollResult {
  const PayrollResult({
    required this.monthKey,
    required this.ruleVersionLabel,
    required this.computedAt,
    required this.workedDays,
    required this.missionDays,
    required this.paidLeaveDays,
    required this.unpaidLeaveDays,
    required this.regularHours,
    required this.overtimeMinutes,
    this.dailyBasisOvertimeMinutes = 0,
    this.monthlyBasisOvertimeMinutes = 0,
    this.overtimeBasis = 'daily',
    this.monthlyRequiredMinutes = 0,
    this.workingDaysCount = 0,
    this.dailyRequiredMinutes = 0,
    this.overtimeMode = 'law',
    this.fixedOvertimeHourlyRateRial = 0,
    this.isMarried = false,
    this.marriageAllowanceRial = 0,
    this.marriageAllowanceInsurable = false,
    this.marriageAllowanceTaxable = false,
    this.fixedBenefits = const <PayrollLine>[],
    this.adjustments = const <MonthlyAdjustment>[],
    this.customDeductionsRial = 0,
    this.shiftWorkEnabled = false,
    this.shiftWorkMorningRate = 0,
    this.shiftWorkEveningRate = 0,
    this.shiftWorkNightRate = 0,
    this.shiftWorkHours = 0,
    this.shiftWorkMorningHours = 0,
    this.shiftWorkEveningHours = 0,
    this.shiftWorkNightHours = 0,
    this.shiftWorkPayRial = 0,
    this.shiftWorkMorningPayRial = 0,
    this.shiftWorkEveningPayRial = 0,
    this.shiftWorkNightPayRial = 0,
    this.shiftWorkDays = const <ShiftWorkDayRecord>[],
    required this.overtimeHours,
    required this.nightHours,
    required this.holidayHours,
    required this.dailyRateRial,
    required this.hourlyRateRial,
    required this.baseSalaryRial,
    required this.seniorityPayRial,
    required this.housingAllowanceRial,
    required this.foodAllowanceRial,
    required this.overtimePayRial,
    required this.nightShiftPayRial,
    required this.holidayPayRial,
    required this.missionPayRial,
    required this.otherEarningsRial,
    required this.grossEarningsRial,
    required this.insuranceEmployeeRial,
    required this.insuranceEmployerRial,
    required this.insuranceBaseRial,
    required this.taxableIncomeRial,
    required this.taxRial,
    required this.unpaidLeaveDeductionRial,
    required this.otherDeductionsRial,
    required this.netPayRial,
  });

  final String monthKey;
  final String ruleVersionLabel;
  final DateTime computedAt;

  // Quantities
  final int workedDays;
  final int missionDays;
  final int paidLeaveDays;
  final int unpaidLeaveDays;
  final double regularHours;

  /// Overtime in whole minutes. This is the stored unit; [overtimeHours] is
  /// only kept for hour totals and is derived from it.
  final int overtimeMinutes;

  /// Overtime under the daily rule and under the monthly rule, so a summary
  /// can show both. [overtimeMinutes] is the one the payroll used.
  final int dailyBasisOvertimeMinutes;
  final int monthlyBasisOvertimeMinutes;

  /// 'daily' or 'monthly'.
  final String overtimeBasis;

  /// Per-month required hours snapshot (Section 2). Old snapshots without
  /// these fields decode as 0 and keep their original numbers.
  final int monthlyRequiredMinutes;
  final int workingDaysCount;
  final int dailyRequiredMinutes;

  /// 'law' or 'fixed_hourly'. Stored in the snapshot so a saved month keeps
  /// the mode it was calculated with.
  final String overtimeMode;

  /// Fixed rial per overtime hour used when [overtimeMode] is 'fixed_hourly'.
  final int fixedOvertimeHourlyRateRial;

  /// Whether the «متأهل» setting was on when the month was calculated.
  final bool isMarried;

  /// Applied marriage allowance in rial (0 when not married or amount is 0).
  final int marriageAllowanceRial;
  final bool marriageAllowanceInsurable;
  final bool marriageAllowanceTaxable;

  /// Applied fixed benefits of the rule snapshot (amount > 0, name non-empty).
  final List<PayrollLine> fixedBenefits;

  /// Custom monthly benefits and deductions copied into the snapshot.
  final List<MonthlyAdjustment> adjustments;

  /// Sum of custom deductions (kind == deduction), taken from net after tax.
  final int customDeductionsRial;

  // --- Shift work snapshot ---

  /// Whether shift work was enabled in the month's rule snapshot.
  final bool shiftWorkEnabled;
  final double shiftWorkMorningRate;
  final double shiftWorkEveningRate;
  final double shiftWorkNightRate;
  final double shiftWorkHours;
  final double shiftWorkMorningHours;
  final double shiftWorkEveningHours;
  final double shiftWorkNightHours;
  final int shiftWorkPayRial;
  final int shiftWorkMorningPayRial;
  final int shiftWorkEveningPayRial;
  final int shiftWorkNightPayRial;

  /// Per-day shift type used in this snapshot (only when shift work is on).
  final List<ShiftWorkDayRecord> shiftWorkDays;

  final double overtimeHours;
  final double nightHours;
  final double holidayHours;

  // Rates
  final int dailyRateRial;
  final int hourlyRateRial;

  // Earnings
  final int baseSalaryRial;
  final int seniorityPayRial;
  final int housingAllowanceRial;
  final int foodAllowanceRial;
  final int overtimePayRial;
  final int nightShiftPayRial;
  final int holidayPayRial;
  final int missionPayRial;
  final int otherEarningsRial;
  final int grossEarningsRial;

  // Deductions
  final int insuranceEmployeeRial;
  final int insuranceEmployerRial;
  final int insuranceBaseRial;
  final int taxableIncomeRial;
  final int taxRial;
  final int unpaidLeaveDeductionRial;
  final int otherDeductionsRial;

  final int netPayRial;

  int get totalDeductionsRial =>
      insuranceEmployeeRial +
      taxRial +
      unpaidLeaveDeductionRial +
      otherDeductionsRial +
      customDeductionsRial;

  /// Custom benefit adjustments that are applied (name non-empty, amount > 0).
  List<PayrollLine> get _customBenefitLines {
    final List<PayrollLine> lines = <PayrollLine>[];
    for (int i = 0; i < adjustments.length; i++) {
      final MonthlyAdjustment entry = adjustments[i];
      if (entry.kind != AdjustmentKind.benefit) continue;
      final String name = entry.name.trim();
      if (name.isEmpty || entry.amountRial <= 0) continue;
      lines.add(PayrollLine(
        key: 'adjustmentBenefit$i',
        label: name,
        amountRial: entry.amountRial,
      ));
    }
    return lines;
  }

  /// Custom deduction adjustments that are applied (name non-empty, amount > 0).
  List<PayrollLine> get _customDeductionLines {
    final List<PayrollLine> lines = <PayrollLine>[];
    for (int i = 0; i < adjustments.length; i++) {
      final MonthlyAdjustment entry = adjustments[i];
      if (entry.kind != AdjustmentKind.deduction) continue;
      final String name = entry.name.trim();
      if (name.isEmpty || entry.amountRial <= 0) continue;
      lines.add(PayrollLine(
        key: 'adjustmentDeduction$i',
        label: name,
        amountRial: entry.amountRial,
      ));
    }
    return lines;
  }

  /// Marriage allowance, fixed benefits and custom benefits of this month.
  /// The payslip earnings table and the Excel rows use this list.
  List<PayrollLine> get monthEarningLines => <PayrollLine>[
        if (marriageAllowanceRial > 0)
          PayrollLine(
              key: 'marriage',
              label: 'حق تاهل',
              amountRial: marriageAllowanceRial),
        ...fixedBenefits,
        ..._customBenefitLines,
      ];

  /// Custom deductions of this month (merged into the payslip deductions).
  List<PayrollLine> get monthDeductionLines => _customDeductionLines;

  /// Rule-based earnings of the month, without the month benefits (marriage,
  /// fixed benefits, custom benefits). Use [earningLines] for the full list
  /// shown in the payslip.
  List<PayrollLine> get regularEarningLines => <PayrollLine>[
        PayrollLine(
            key: 'base', label: 'حقوق پایه', amountRial: baseSalaryRial),
        if (seniorityPayRial > 0)
          PayrollLine(
              key: 'seniority',
              label: 'پایه سنوات',
              amountRial: seniorityPayRial),
        if (housingAllowanceRial > 0)
          PayrollLine(
              key: 'housing',
              label: 'حق مسکن',
              amountRial: housingAllowanceRial),
        if (foodAllowanceRial > 0)
          PayrollLine(
              key: 'food', label: 'بن خواربار', amountRial: foodAllowanceRial),
        if (overtimePayRial > 0)
          PayrollLine(
              key: 'overtime',
              label: 'اضافه‌کاری',
              amountRial: overtimePayRial),
        if (nightShiftPayRial > 0)
          PayrollLine(
              key: 'night', label: 'فوق‌العاده شب‌کاری',
              amountRial: nightShiftPayRial),
        if (shiftWorkPayRial > 0)
          PayrollLine(
              key: 'shiftWork',
              label: 'فوق‌العاده نوبت‌کاری',
              amountRial: shiftWorkPayRial),
        if (holidayPayRial > 0)
          PayrollLine(
              key: 'holiday', label: 'فوق‌العاده تعطیل',
              amountRial: holidayPayRial),
        if (missionPayRial > 0)
          PayrollLine(
              key: 'mission',
              label: 'کمک‌هزینه ماموریت',
              amountRial: missionPayRial),
        if (otherEarningsRial > 0)
          PayrollLine(
              key: 'other', label: 'سایر مزایا', amountRial: otherEarningsRial),
      ];

  /// Full earnings list shown in the app and payslip: rule earnings plus
  /// marriage allowance, fixed benefits and custom benefits.
  List<PayrollLine> get earningLines => <PayrollLine>[
        ...regularEarningLines,
        ...monthEarningLines,
      ];

  /// Rule-based deductions, without the custom monthly deductions. Use
  /// [deductionLines] for the full list shown in the payslip.
  List<PayrollLine> get regularDeductionLines => <PayrollLine>[
        if (insuranceEmployeeRial > 0)
          PayrollLine(
              key: 'insurance',
              label: 'بیمه تامین اجتماعی (سهم کارگر)',
              amountRial: insuranceEmployeeRial),
        if (taxRial > 0)
          PayrollLine(
              key: 'tax', label: 'مالیات بر درآمد', amountRial: taxRial),
        if (unpaidLeaveDeductionRial > 0)
          PayrollLine(
              key: 'unpaidLeave',
              label: unpaidLeaveDays > 0
                  ? 'کسور مرخصی بدون حقوق '
                      '(${toPersianDigits(unpaidLeaveDays)} روز)'
                  : 'کسر مرخصی بدون حقوق',
              amountRial: unpaidLeaveDeductionRial),
        if (otherDeductionsRial > 0)
          PayrollLine(
              key: 'otherDeduction',
              label: 'سایر کسورات',
              amountRial: otherDeductionsRial),
      ];

  /// Full deduction list shown in the app and payslip: rule deductions plus
  /// custom monthly deductions.
  List<PayrollLine> get deductionLines => <PayrollLine>[
        ...regularDeductionLines,
        ...monthDeductionLines,
      ];

  /// Sum of the displayed earning lines. For a calculated result this equals
  /// [grossEarningsRial]; tests pin that invariant.
  int get earningLinesTotalRial => earningLines.fold<int>(
        0,
        (int sum, PayrollLine line) => sum + line.amountRial,
      );

  /// Sum of the displayed deduction lines. For a calculated result this
  /// equals [totalDeductionsRial]; tests pin that invariant.
  int get deductionLinesTotalRial => deductionLines.fold<int>(
        0,
        (int sum, PayrollLine line) => sum + line.amountRial,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'monthKey': monthKey,
        'ruleVersionLabel': ruleVersionLabel,
        'computedAt': computedAt.toIso8601String(),
        'workedDays': workedDays,
        'missionDays': missionDays,
        'paidLeaveDays': paidLeaveDays,
        'unpaidLeaveDays': unpaidLeaveDays,
        'regularHours': regularHours,
        'overtimeMinutes': overtimeMinutes,
        'dailyBasisOvertimeMinutes': dailyBasisOvertimeMinutes,
        'monthlyBasisOvertimeMinutes': monthlyBasisOvertimeMinutes,
        'overtimeBasis': overtimeBasis,
        'monthly_required_minutes': monthlyRequiredMinutes,
        'working_days_count': workingDaysCount,
        'daily_required_minutes': dailyRequiredMinutes,
        'overtime_mode': overtimeMode,
        'fixed_overtime_hourly_rate': fixedOvertimeHourlyRateRial,
        'is_married': isMarried,
        'marriage_allowance': marriageAllowanceRial,
        'marriage_allowance_insurable': marriageAllowanceInsurable,
        'marriage_allowance_taxable': marriageAllowanceTaxable,
        'fixed_benefits':
            fixedBenefits.map((PayrollLine line) => line.toJson()).toList(),
        'adjustments':
            adjustments.map((MonthlyAdjustment a) => a.toJson()).toList(),
        'custom_deductions': customDeductionsRial,
        'shift_work_enabled': shiftWorkEnabled,
        'shift_work_morning_rate': shiftWorkMorningRate,
        'shift_work_evening_rate': shiftWorkEveningRate,
        'shift_work_night_rate': shiftWorkNightRate,
        'shiftWorkHours': shiftWorkHours,
        'shiftWorkMorningHours': shiftWorkMorningHours,
        'shiftWorkEveningHours': shiftWorkEveningHours,
        'shiftWorkNightHours': shiftWorkNightHours,
        'shiftWorkPayRial': shiftWorkPayRial,
        'shiftWorkMorningPayRial': shiftWorkMorningPayRial,
        'shiftWorkEveningPayRial': shiftWorkEveningPayRial,
        'shiftWorkNightPayRial': shiftWorkNightPayRial,
        'shift_work_days': shiftWorkDays
            .map((ShiftWorkDayRecord day) => day.toJson())
            .toList(),
        'overtimeHours': overtimeHours,
        'nightHours': nightHours,
        'holidayHours': holidayHours,
        'dailyRateRial': dailyRateRial,
        'hourlyRateRial': hourlyRateRial,
        'baseSalaryRial': baseSalaryRial,
        'seniorityPayRial': seniorityPayRial,
        'housingAllowanceRial': housingAllowanceRial,
        'foodAllowanceRial': foodAllowanceRial,
        'overtimePayRial': overtimePayRial,
        'nightShiftPayRial': nightShiftPayRial,
        'holidayPayRial': holidayPayRial,
        'missionPayRial': missionPayRial,
        'otherEarningsRial': otherEarningsRial,
        'grossEarningsRial': grossEarningsRial,
        'insuranceEmployeeRial': insuranceEmployeeRial,
        'insuranceEmployerRial': insuranceEmployerRial,
        'insuranceBaseRial': insuranceBaseRial,
        'taxableIncomeRial': taxableIncomeRial,
        'taxRial': taxRial,
        'unpaidLeaveDeductionRial': unpaidLeaveDeductionRial,
        'otherDeductionsRial': otherDeductionsRial,
        'netPayRial': netPayRial,
      };

  /// Tolerant parser: missing numeric fields fall back to zero.
  factory PayrollResult.fromJson(Map<String, dynamic> json) {
    int i(String key) => (json[key] as num?)?.round() ?? 0;
    double d(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return PayrollResult(
      monthKey: (json['monthKey'] as String?) ?? '',
      ruleVersionLabel: (json['ruleVersionLabel'] as String?) ?? '',
      computedAt:
          DateTime.tryParse((json['computedAt'] as String?) ?? '') ??
              DateTime(2000),
      workedDays: i('workedDays'),
      missionDays: i('missionDays'),
      paidLeaveDays: i('paidLeaveDays'),
      unpaidLeaveDays: i('unpaidLeaveDays'),
      regularHours: d('regularHours'),
      // A snapshot saved before schema 4 only holds hours.
      overtimeMinutes: json['overtimeMinutes'] != null
          ? i('overtimeMinutes')
          : (d('overtimeHours') * 60).round(),
      dailyBasisOvertimeMinutes: json['dailyBasisOvertimeMinutes'] != null
          ? i('dailyBasisOvertimeMinutes')
          : (json['overtimeMinutes'] != null
              ? i('overtimeMinutes')
              : (d('overtimeHours') * 60).round()),
      monthlyBasisOvertimeMinutes: json['monthlyBasisOvertimeMinutes'] != null
          ? i('monthlyBasisOvertimeMinutes')
          : (json['overtimeMinutes'] != null
              ? i('overtimeMinutes')
              : (d('overtimeHours') * 60).round()),
      overtimeBasis: (json['overtimeBasis'] as String?) ?? 'daily',
      monthlyRequiredMinutes: i('monthly_required_minutes'),
      workingDaysCount: i('working_days_count'),
      dailyRequiredMinutes: i('daily_required_minutes'),
      overtimeMode: (json['overtime_mode'] as String?) ?? 'law',
      fixedOvertimeHourlyRateRial: i('fixed_overtime_hourly_rate'),
      isMarried: (json['is_married'] as bool?) ?? false,
      marriageAllowanceRial: i('marriage_allowance'),
      marriageAllowanceInsurable:
          (json['marriage_allowance_insurable'] as bool?) ?? false,
      marriageAllowanceTaxable:
          (json['marriage_allowance_taxable'] as bool?) ?? false,
      fixedBenefits:
          ((json['fixed_benefits'] as List<dynamic>?) ?? const <dynamic>[])
              .whereType<Map<dynamic, dynamic>>()
              .map((Map<dynamic, dynamic> entry) => PayrollLine.fromJson(
                  Map<String, dynamic>.from(entry)))
              .toList(growable: false),
      adjustments: MonthlyAdjustment.listFromJson(json['adjustments']),
      customDeductionsRial: i('custom_deductions'),
      shiftWorkEnabled: (json['shift_work_enabled'] as bool?) ?? false,
      shiftWorkMorningRate:
          (json['shift_work_morning_rate'] as num?)?.toDouble() ?? 0,
      shiftWorkEveningRate:
          (json['shift_work_evening_rate'] as num?)?.toDouble() ?? 0,
      shiftWorkNightRate:
          (json['shift_work_night_rate'] as num?)?.toDouble() ?? 0,
      shiftWorkHours: d('shiftWorkHours'),
      shiftWorkMorningHours: d('shiftWorkMorningHours'),
      shiftWorkEveningHours: d('shiftWorkEveningHours'),
      shiftWorkNightHours: d('shiftWorkNightHours'),
      shiftWorkPayRial: i('shiftWorkPayRial'),
      shiftWorkMorningPayRial: i('shiftWorkMorningPayRial'),
      shiftWorkEveningPayRial: i('shiftWorkEveningPayRial'),
      shiftWorkNightPayRial: i('shiftWorkNightPayRial'),
      shiftWorkDays: ((json['shift_work_days'] as List<dynamic>?) ??
              const <dynamic>[])
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> entry) => ShiftWorkDayRecord.fromJson(
              Map<String, dynamic>.from(entry)))
          .toList(growable: false),
      overtimeHours: d('overtimeHours'),
      nightHours: d('nightHours'),
      holidayHours: d('holidayHours'),
      dailyRateRial: i('dailyRateRial'),
      hourlyRateRial: i('hourlyRateRial'),
      baseSalaryRial: i('baseSalaryRial'),
      seniorityPayRial: i('seniorityPayRial'),
      housingAllowanceRial: i('housingAllowanceRial'),
      foodAllowanceRial: i('foodAllowanceRial'),
      overtimePayRial: i('overtimePayRial'),
      nightShiftPayRial: i('nightShiftPayRial'),
      holidayPayRial: i('holidayPayRial'),
      missionPayRial: i('missionPayRial'),
      otherEarningsRial: i('otherEarningsRial'),
      grossEarningsRial: i('grossEarningsRial'),
      insuranceEmployeeRial: i('insuranceEmployeeRial'),
      insuranceEmployerRial: i('insuranceEmployerRial'),
      insuranceBaseRial: i('insuranceBaseRial'),
      taxableIncomeRial: i('taxableIncomeRial'),
      taxRial: i('taxRial'),
      unpaidLeaveDeductionRial: i('unpaidLeaveDeductionRial'),
      otherDeductionsRial: i('otherDeductionsRial'),
      netPayRial: i('netPayRial'),
    );
  }

  String encode() => jsonEncode(toJson());

  factory PayrollResult.decode(String source) =>
      PayrollResult.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
