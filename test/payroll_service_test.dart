import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/mission.dart';
import 'package:time_personeli/models/monthly_adjustment.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/payroll_service.dart';

/// The engine is pure Dart, so these tests pin every formula to the rial.
void main() {
  const PayrollService service = PayrollService();
  final JalaliMonth month = JalaliMonth(1404, 9);
  final List<DateTime> days = month.days;

  LawParameters baseParameters() => LawParameters.initial().copyWith(
        baseMonthlySalaryRial: 120000000,
        housingAllowanceRial: 9000000,
        foodAllowanceRial: 22000000,
        dailyDivisor: 30,
        standardDailyHours: 8,
        overtimeMultiplier: 1.4,
        nightShiftExtraRate: 0.35,
        holidayExtraRate: 0.4,
        employeeInsuranceRate: 0.07,
        employerInsuranceRate: 0.23,
        insuranceCeilingRial: 0,
        taxExemptionMonthlyRial: 0,
        seniorityAnnualRate: 0,
        seniorityYears: 0,
        missionAllowancePerDayRial: 3000000,
        taxBrackets: const <TaxBracket>[
          TaxBracket(upToRial: 100000000, rate: 0.10),
          TaxBracket(upToRial: null, rate: 0.20),
        ],
      );

  WorkDay day(
    int index, {
    double regular = 0,
    int overtimeMinutes = 0,
    double night = 0,
    bool holiday = false,
    LeaveType? leave,
    int? missionId,
  }) =>
      WorkDay(
        date: days[index],
        regularHours: regular,
        overtimeMinutes: overtimeMinutes,
        nightHours: night,
        isHoliday: holiday,
        leaveType: leave,
        missionId: missionId,
        updatedAt: DateTime(2025, 1, 1),
      );

  test('computes overtime, night, holiday, insurance and tax to the rial', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        day(1, regular: 8, overtimeMinutes: 360, night: 4),
        day(2, regular: 8, overtimeMinutes: 240, night: 2, holiday: true),
        day(3, leave: LeaveType.paid),
      ],
      missions: <Mission>[
        Mission(
          startDate: days[5],
          endDate: days[6],
          destination: 'شیراز',
          createdAt: DateTime(2025, 1, 1),
        ),
      ],
      computedAt: DateTime(2025, 1, 1),
    );

    // daily = 120,000,000 / 30 = 4,000,000; hourly = 4,000,000 / 8 = 500,000
    expect(result.dailyRateRial, 4000000);
    expect(result.hourlyRateRial, 500000);
    expect(result.regularHours, 16);
    expect(result.overtimeHours, 10);
    expect(result.nightHours, 6);
    expect(result.holidayHours, 8);
    expect(result.workedDays, 2);
    expect(result.paidLeaveDays, 1);
    expect(result.missionDays, 2);

    expect(result.overtimePayRial, 7000000); // 10 * 500,000 * 1.4
    expect(result.nightShiftPayRial, 1050000); // 6 * 500,000 * 0.35
    expect(result.holidayPayRial, 1600000); // 8 * 500,000 * 0.4
    expect(result.missionPayRial, 6000000); // 2 * 3,000,000

    expect(result.grossEarningsRial, 166650000);
    expect(result.insuranceBaseRial, 160650000); // mission is not insurable
    expect(result.insuranceEmployeeRial, 11245500);
    expect(result.insuranceEmployerRial, 36949500);
    expect(result.taxableIncomeRial, 155404500);
    expect(result.taxRial, 21080900);
    expect(result.netPayRial, 134323600);
  });

  test('leave and mission on the same day: mission wins', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        day(0, leave: LeaveType.unpaid),
        day(1, leave: LeaveType.paid),
      ],
      missions: <Mission>[
        Mission(
          startDate: days[1],
          endDate: days[1],
          destination: 'اصفهان',
          createdAt: DateTime(2025, 1, 1),
        ),
      ],
    );

    expect(result.missionDays, 1);
    expect(result.paidLeaveDays, 0);
    expect(result.unpaidLeaveDays, 1);
    // The unpaid day is not a mission day, so one daily rate is deducted.
    expect(result.unpaidLeaveDeductionRial, 4000000);
    expect(result.missionPayRial, 3000000);
  });

  test('mission allowance overrides the rule parameter', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: <Mission>[
        Mission(
          startDate: days[10],
          endDate: days[12],
          destination: 'تبریز',
          allowancePerDayRial: 5000000,
          createdAt: DateTime(2025, 1, 1),
        ),
      ],
    );

    expect(result.missionDays, 3);
    expect(result.missionPayRial, 15000000);
  });

  test('mission days are clipped to the month', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: <Mission>[
        Mission(
          // Starts in the previous month, ends on day 2 of this month.
          startDate: JalaliMonth(1404, 8).lastDay,
          endDate: days[1],
          destination: 'مشهد',
          allowancePerDayRial: 1000000,
          createdAt: DateTime(2025, 1, 1),
        ),
      ],
    );

    expect(result.missionDays, 2);
    expect(result.missionPayRial, 2000000);
  });

  test('insurance ceiling caps the insurance base', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters().copyWith(insuranceCeilingRial: 50000000),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );

    expect(result.insuranceBaseRial, 50000000);
    expect(result.insuranceEmployeeRial, 3500000);
    expect(result.insuranceEmployerRial, 11500000);
  });

  test('a rule change never alters an already saved month', () {
    final LawParameters original = baseParameters();
    final List<WorkDay> workDays = <WorkDay>[
      day(1, regular: 8, overtimeMinutes: 480),
    ];
    final PayrollResult first = service.calculate(
      month: month,
      parameters: original,
      ruleVersionLabel: 'نسخه ۱',
      workDays: workDays,
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    final MonthlyCalc saved = MonthlyCalc(
      monthKey: month.key,
      monthStart: month.firstDay,
      lawVersionId: 1,
      lawVersionLabel: 'نسخه ۱',
      parameters: original,
      result: first,
      computedAt: first.computedAt,
    );

    // Overtime multiplier is edited after the month was saved.
    final LawParameters changed =
        original.copyWith(overtimeMultiplier: 2.0);
    final PayrollResult second = service.calculate(
      month: month,
      parameters: changed,
      ruleVersionLabel: 'نسخه ۲',
      workDays: workDays,
      missions: const <Mission>[],
    );
    expect(second.overtimePayRial, isNot(first.overtimePayRial));

    // The stored snapshot still returns the original numbers and rules.
    final MonthlyCalc restored = MonthlyCalc.fromDbMap(saved.toDbMap());
    expect(restored.parameters.overtimeMultiplier, 1.4);
    expect(restored.result.netPayRial, first.netPayRial);
    expect(restored.result.overtimePayRial, first.overtimePayRial);
    expect(restored.result.ruleVersionLabel, 'نسخه ۱');
  });

  test('overtime is priced from minutes with the same multiplier', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, regular: 8, overtimeMinutes: 140)],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    expect(result.overtimeMinutes, 140);
    // 140 minutes = 7/3 hours * 500,000 * 1.4.
    expect(result.overtimePayRial, ((140 / 60) * 500000 * 1.4).round());
    expect(result.overtimeMode, 'law');
    expect(result.fixedOvertimeHourlyRateRial, 0);
  });

  test('law overtime mode keeps the rule-based formula', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, regular: 8, overtimeMinutes: 140)],
      missions: const <Mission>[],
      overtimeMode: 'law',
      fixedOvertimeHourlyRate: 100000,
    );

    // The fixed rate is ignored in law mode.
    expect(result.overtimePayRial, ((140 / 60) * 500000 * 1.4).round());
    expect(result.overtimeMode, 'law');
  });

  test('fixed hourly mode pays a fixed rate per overtime hour', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, regular: 8, overtimeMinutes: 140)],
      missions: const <Mission>[],
      overtimeMode: 'fixed_hourly',
      fixedOvertimeHourlyRate: 100000,
    );

    // 140 minutes = 2.3333 h at 100,000 rial per hour = 233,333.33 rial.
    expect(result.overtimePayRial, 233333);
    expect(result.overtimeMode, 'fixed_hourly');
    expect(result.fixedOvertimeHourlyRateRial, 100000);
  });

  test('fixed hourly mode with zero overtime pays nothing', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      overtimeMode: 'fixed_hourly',
      fixedOvertimeHourlyRate: 100000,
    );

    expect(result.overtimeMinutes, 0);
    expect(result.overtimePayRial, 0);
  });

  test('snapshot keeps the overtime mode and rate after settings change', () {
    final PayrollResult first = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, regular: 8, overtimeMinutes: 140)],
      missions: const <Mission>[],
      overtimeMode: 'fixed_hourly',
      fixedOvertimeHourlyRate: 100000,
      computedAt: DateTime(2025, 1, 1),
    );
    final MonthlyCalc saved = MonthlyCalc(
      monthKey: month.key,
      monthStart: month.firstDay,
      lawVersionId: 1,
      lawVersionLabel: 'test',
      parameters: baseParameters(),
      result: first,
      computedAt: first.computedAt,
    );

    final MonthlyCalc restored = MonthlyCalc.fromDbMap(saved.toDbMap());
    expect(restored.result.overtimeMode, 'fixed_hourly');
    expect(restored.result.fixedOvertimeHourlyRateRial, 100000);
    expect(restored.result.overtimePayRial, 233333);
  });

  test('a snapshot without overtime mode defaults to law', () {
    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'overtimeMinutes': 140,
      'overtimePayRial': 123456,
      'netPayRial': 1000000,
    };
    final PayrollResult parsed = PayrollResult.fromJson(oldJson);
    expect(parsed.overtimeMode, 'law');
    expect(parsed.fixedOvertimeHourlyRateRial, 0);
    // Stored numbers are kept exactly.
    expect(parsed.overtimePayRial, 123456);
    expect(parsed.netPayRial, 1000000);
  });

  test('a snapshot saved before the minutes change still parses', () {
    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'ruleVersionLabel': 'قدیمی',
      'computedAt': '2025-01-01T00:00:00.000',
      'workedDays': 1,
      'missionDays': 0,
      'paidLeaveDays': 0,
      'unpaidLeaveDays': 0,
      'regularHours': 8.0,
      'overtimeHours': 2.5,
      'nightHours': 0.0,
      'holidayHours': 0.0,
      'dailyRateRial': 0,
      'hourlyRateRial': 0,
      'baseSalaryRial': 0,
      'seniorityPayRial': 0,
      'housingAllowanceRial': 0,
      'foodAllowanceRial': 0,
      'overtimePayRial': 0,
      'nightShiftPayRial': 0,
      'holidayPayRial': 0,
      'missionPayRial': 0,
      'otherEarningsRial': 0,
      'grossEarningsRial': 0,
      'insuranceEmployeeRial': 0,
      'insuranceEmployerRial': 0,
      'insuranceBaseRial': 0,
      'taxableIncomeRial': 0,
      'taxRial': 0,
      'unpaidLeaveDeductionRial': 0,
      'otherDeductionsRial': 0,
      'netPayRial': 0,
    };

    final PayrollResult parsed = PayrollResult.fromJson(oldJson);
    expect(parsed.overtimeMinutes, 150);
    expect(parsed.dailyBasisOvertimeMinutes, 150);
    expect(parsed.monthlyBasisOvertimeMinutes, 150);
    expect(parsed.overtimeBasis, 'daily');
  });

  test('marriage allowance is applied only when married and amount > 0', () {
    final LawParameters params =
        baseParameters().copyWith(marriageAllowanceRial: 10000000);
    final PayrollResult married = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
    );
    expect(married.isMarried, isTrue);
    expect(married.marriageAllowanceRial, 10000000);
    expect(married.marriageAllowanceInsurable, isTrue);
    expect(married.marriageAllowanceTaxable, isTrue);
    expect(married.grossEarningsRial, 161000000);
    expect(
      married.earningLines.any((PayrollLine line) =>
          line.key == 'marriage' && line.amountRial == 10000000),
      isTrue,
    );

    final PayrollResult unmarried = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: false,
    );
    expect(unmarried.marriageAllowanceRial, 0);
    expect(unmarried.grossEarningsRial, 151000000);
    expect(
      unmarried.earningLines.any((PayrollLine line) => line.key == 'marriage'),
      isFalse,
    );

    final PayrollResult zero = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
    );
    expect(zero.marriageAllowanceRial, 0);
    expect(zero.grossEarningsRial, 151000000);
  });

  test('non-insurable marriage allowance stays out of the insurance base', () {
    final LawParameters params = baseParameters().copyWith(
      marriageAllowanceRial: 10000000,
      marriageAllowanceInsurable: false,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
    );

    expect(result.grossEarningsRial, 161000000);
    expect(result.insuranceBaseRial, 151000000);
    expect(result.insuranceEmployeeRial, (151000000 * 0.07).round());
  });

  test('non-taxable marriage allowance stays out of the tax base', () {
    final LawParameters taxable = baseParameters()
        .copyWith(marriageAllowanceRial: 10000000);
    final LawParameters exempt = taxable.copyWith(
      marriageAllowanceTaxable: false,
    );
    final PayrollResult withTax = service.calculate(
      month: month,
      parameters: taxable,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
    );
    final PayrollResult noTax = service.calculate(
      month: month,
      parameters: exempt,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
    );

    expect(noTax.grossEarningsRial, withTax.grossEarningsRial);
    expect(noTax.insuranceEmployeeRial, withTax.insuranceEmployeeRial);
    expect(withTax.taxableIncomeRial - noTax.taxableIncomeRial, 10000000);
    expect(noTax.taxRial, lessThan(withTax.taxRial));
  });

  test('marriage snapshot keeps its numbers after a settings change', () {
    final LawParameters params = baseParameters().copyWith(
      marriageAllowanceRial: 10000000,
      marriageAllowanceInsurable: false,
      marriageAllowanceTaxable: false,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
      computedAt: DateTime(2025, 1, 1),
    );
    final MonthlyCalc saved = MonthlyCalc(
      monthKey: month.key,
      monthStart: month.firstDay,
      lawVersionId: 1,
      lawVersionLabel: 'test',
      parameters: params,
      result: result,
      computedAt: result.computedAt,
    );
    final MonthlyCalc restored = MonthlyCalc.fromDbMap(saved.toDbMap());

    expect(restored.parameters.marriageAllowanceRial, 10000000);
    expect(restored.parameters.marriageAllowanceInsurable, isFalse);
    expect(restored.parameters.marriageAllowanceTaxable, isFalse);
    expect(restored.result.isMarried, isTrue);
    expect(restored.result.marriageAllowanceRial, 10000000);
    expect(restored.result.netPayRial, result.netPayRial);
  });

  test('old snapshot without marriage fields defaults to no allowance', () {
    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'grossEarningsRial': 160000000,
      'taxableIncomeRial': 140000000,
      'netPayRial': 145000000,
    };
    final PayrollResult parsed = PayrollResult.fromJson(oldJson);
    expect(parsed.isMarried, isFalse);
    expect(parsed.marriageAllowanceRial, 0);
    expect(parsed.grossEarningsRial, 160000000);
    expect(parsed.netPayRial, 145000000);
    expect(
      parsed.earningLines.any((PayrollLine line) => line.key == 'marriage'),
      isFalse,
    );

    final LawParameters oldParams = LawParameters.fromJson(
      <String, dynamic>{'baseMonthlySalaryRial': 120000000},
    );
    expect(oldParams.marriageAllowanceRial, 0);
    expect(oldParams.marriageAllowanceInsurable, isTrue);
    expect(oldParams.marriageAllowanceTaxable, isTrue);
  });

  test('fixed benefit with zero amount or empty name is not applied', () {
    final LawParameters zeroAmount = baseParameters().copyWith(
      fixedBenefit1Name: 'حق مسکن',
      fixedBenefit1AmountRial: 0,
    );
    final PayrollResult noAmount = service.calculate(
      month: month,
      parameters: zeroAmount,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );
    expect(noAmount.grossEarningsRial, 151000000);
    expect(noAmount.fixedBenefits, isEmpty);
    expect(
      noAmount.earningLines.any((PayrollLine line) =>
          line.key == 'fixedBenefit1'),
      isFalse,
    );

    final LawParameters emptyName = baseParameters().copyWith(
      fixedBenefit1Name: '   ',
      fixedBenefit1AmountRial: 15000000,
    );
    final PayrollResult noName = service.calculate(
      month: month,
      parameters: emptyName,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );
    expect(noName.grossEarningsRial, 151000000);
    expect(noName.fixedBenefits, isEmpty);
  });

  test('a fixed benefit with name and amount is added to gross', () {
    final LawParameters params = baseParameters().copyWith(
      fixedBenefit1Name: 'حق مسکن ویژه',
      fixedBenefit1AmountRial: 15000000,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );

    expect(result.grossEarningsRial, 166000000);
    expect(result.insuranceBaseRial, 166000000);
    expect(result.fixedBenefits, hasLength(1));
    expect(result.fixedBenefits.single.label, 'حق مسکن ویژه');
    expect(result.fixedBenefits.single.amountRial, 15000000);
    expect(
      result.earningLines.any((PayrollLine line) =>
          line.key == 'fixedBenefit1' &&
          line.label == 'حق مسکن ویژه' &&
          line.amountRial == 15000000),
      isTrue,
    );
  });

  test('a non-insurable fixed benefit stays out of the insurance base', () {
    final LawParameters params = baseParameters().copyWith(
      fixedBenefit1Name: 'حق مسکن ویژه',
      fixedBenefit1AmountRial: 15000000,
      fixedBenefit1Insurable: false,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );

    expect(result.grossEarningsRial, 166000000);
    expect(result.insuranceBaseRial, 151000000);
    expect(result.insuranceEmployeeRial, (151000000 * 0.07).round());
  });

  test('a non-taxable fixed benefit stays out of the tax base', () {
    final LawParameters taxable = baseParameters().copyWith(
      fixedBenefit1Name: 'حق مسکن ویژه',
      fixedBenefit1AmountRial: 15000000,
      fixedBenefit1Taxable: true,
    );
    final LawParameters exempt = taxable.copyWith(fixedBenefit1Taxable: false);
    final PayrollResult withTax = service.calculate(
      month: month,
      parameters: taxable,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );
    final PayrollResult noTax = service.calculate(
      month: month,
      parameters: exempt,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );

    expect(noTax.grossEarningsRial, withTax.grossEarningsRial);
    expect(noTax.insuranceEmployeeRial, withTax.insuranceEmployeeRial);
    expect(withTax.taxableIncomeRial - noTax.taxableIncomeRial, 15000000);
    expect(noTax.taxRial, lessThan(withTax.taxRial));
  });

  test('both fixed benefits can be applied together', () {
    final LawParameters params = baseParameters().copyWith(
      fixedBenefit1Name: 'حق مسکن',
      fixedBenefit1AmountRial: 15000000,
      fixedBenefit1Insurable: true,
      fixedBenefit1Taxable: true,
      fixedBenefit2Name: 'بن کارگری',
      fixedBenefit2AmountRial: 10000000,
      fixedBenefit2Insurable: false,
      fixedBenefit2Taxable: true,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );

    expect(result.grossEarningsRial, 176000000);
    // Only the first benefit is insurable: 151,000,000 + 15,000,000.
    expect(result.insuranceBaseRial, 166000000);
    expect(result.fixedBenefits, hasLength(2));
    expect(result.fixedBenefits[0].label, 'حق مسکن');
    expect(result.fixedBenefits[0].amountRial, 15000000);
    expect(result.fixedBenefits[1].label, 'بن کارگری');
    expect(result.fixedBenefits[1].amountRial, 10000000);
  });

  test('fixed benefits survive a snapshot round trip', () {
    final LawParameters params = baseParameters().copyWith(
      fixedBenefit1Name: 'کمک مسکن',
      fixedBenefit1AmountRial: 15000000,
      fixedBenefit1Insurable: false,
      fixedBenefit1Taxable: true,
      fixedBenefit2Name: 'بن تجاری',
      fixedBenefit2AmountRial: 10000000,
      fixedBenefit2Insurable: true,
      fixedBenefit2Taxable: false,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    final MonthlyCalc saved = MonthlyCalc(
      monthKey: month.key,
      monthStart: month.firstDay,
      lawVersionId: 1,
      lawVersionLabel: 'test',
      parameters: params,
      result: result,
      computedAt: result.computedAt,
    );
    final MonthlyCalc restored = MonthlyCalc.fromDbMap(saved.toDbMap());

    expect(restored.parameters.fixedBenefit1Name, 'کمک مسکن');
    expect(restored.parameters.fixedBenefit1AmountRial, 15000000);
    expect(restored.parameters.fixedBenefit1Insurable, isFalse);
    expect(restored.parameters.fixedBenefit1Taxable, isTrue);
    expect(restored.parameters.fixedBenefit2Name, 'بن تجاری');
    expect(restored.parameters.fixedBenefit2AmountRial, 10000000);
    expect(restored.parameters.fixedBenefit2Insurable, isTrue);
    expect(restored.parameters.fixedBenefit2Taxable, isFalse);
    expect(restored.result.fixedBenefits, hasLength(2));
    expect(restored.result.fixedBenefits[0].label, 'کمک مسکن');
    expect(restored.result.netPayRial, result.netPayRial);
  });

  test('old snapshot without fixed benefit fields adds nothing', () {
    final LawParameters oldParams = LawParameters.fromJson(
      <String, dynamic>{'baseMonthlySalaryRial': 120000000},
    );
    expect(oldParams.fixedBenefit1Name, 'حق مسکن');
    expect(oldParams.fixedBenefit1AmountRial, 0);
    expect(oldParams.fixedBenefit1Insurable, isTrue);
    expect(oldParams.fixedBenefit1Taxable, isTrue);
    expect(oldParams.fixedBenefit2Name, 'بن کارگری');
    expect(oldParams.fixedBenefit2AmountRial, 0);
    expect(oldParams.fixedBenefit2Insurable, isFalse);
    expect(oldParams.fixedBenefit2Taxable, isTrue);

    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'grossEarningsRial': 160000000,
      'netPayRial': 145000000,
    };
    final PayrollResult parsed = PayrollResult.fromJson(oldJson);
    expect(parsed.fixedBenefits, isEmpty);
    expect(
      parsed.earningLines.any((PayrollLine line) =>
          line.key == 'fixedBenefit1' || line.key == 'fixedBenefit2'),
      isFalse,
    );
    expect(parsed.grossEarningsRial, 160000000);
    expect(parsed.netPayRial, 145000000);
  });

  MonthlyAdjustment benefit(
    String name,
    int amount, {
    bool insurable = true,
    bool taxable = true,
  }) =>
      MonthlyAdjustment(
        yearMonth: month.key,
        kind: AdjustmentKind.benefit,
        name: name,
        amountRial: amount,
        insurable: insurable,
        taxable: taxable,
        createdAt: 0,
      );

  MonthlyAdjustment deduction(String name, int amount) => MonthlyAdjustment(
        yearMonth: month.key,
        kind: AdjustmentKind.deduction,
        name: name,
        amountRial: amount,
        insurable: false,
        taxable: false,
        createdAt: 0,
      );

  test('custom benefit with insurable=true joins the insurance base', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      adjustments: <MonthlyAdjustment>[benefit('پاداش', 5000000)],
    );

    expect(result.grossEarningsRial, 156000000);
    expect(result.insuranceBaseRial, 156000000);
    expect(result.insuranceEmployeeRial, (156000000 * 0.07).round());
    expect(result.taxableIncomeRial,
        156000000 - (156000000 * 0.07).round());
    expect(result.adjustments, hasLength(1));
    expect(
      result.earningLines.any((PayrollLine line) =>
          line.label == 'پاداش' && line.amountRial == 5000000),
      isTrue,
    );
  });

  test('custom benefit with insurable=false stays out of the insurance base',
      () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      adjustments: <MonthlyAdjustment>[
        benefit('کمک', 5000000, insurable: false),
      ],
    );

    expect(result.grossEarningsRial, 156000000);
    expect(result.insuranceBaseRial, 151000000);
    expect(result.insuranceEmployeeRial, (151000000 * 0.07).round());
    expect(result.taxableIncomeRial,
        156000000 - (151000000 * 0.07).round());
  });

  test('custom benefit with taxable=false stays out of the tax base', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      adjustments: <MonthlyAdjustment>[
        benefit('کمک', 5000000, taxable: false),
      ],
    );

    expect(result.grossEarningsRial, 156000000);
    expect(result.insuranceBaseRial, 156000000);
    expect(result.taxableIncomeRial,
        151000000 - (156000000 * 0.07).round());
  });

  test('custom deduction reduces only net pay, after tax', () {
    final PayrollResult without = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );
    final PayrollResult withDeduction = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      adjustments: <MonthlyAdjustment>[deduction('وام', 2000000)],
    );

    expect(withDeduction.grossEarningsRial, without.grossEarningsRial);
    expect(withDeduction.insuranceBaseRial, without.insuranceBaseRial);
    expect(withDeduction.insuranceEmployeeRial, without.insuranceEmployeeRial);
    expect(withDeduction.taxableIncomeRial, without.taxableIncomeRial);
    expect(withDeduction.taxRial, without.taxRial);
    expect(withDeduction.customDeductionsRial, 2000000);
    expect(withDeduction.totalDeductionsRial,
        without.totalDeductionsRial + 2000000);
    expect(withDeduction.netPayRial, without.netPayRial - 2000000);
    expect(
      withDeduction.deductionLines.any((PayrollLine line) =>
          line.label == 'وام' && line.amountRial == 2000000),
      isTrue,
    );
    expect(
      without.deductionLines.any((PayrollLine line) => line.label == 'وام'),
      isFalse,
    );
  });

  test('several custom benefits and deductions combine correctly', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      adjustments: <MonthlyAdjustment>[
        benefit('پاداش', 5000000),
        benefit('کمک', 3000000, insurable: false, taxable: false),
        deduction('وام', 2000000),
        deduction('جریمه', 1000000),
      ],
    );

    // Gross = 151,000,000 + 5,000,000 + 3,000,000.
    expect(result.grossEarningsRial, 159000000);
    // Only «پاداش» is insurable: 151,000,000 + 5,000,000.
    expect(result.insuranceBaseRial, 156000000);
    expect(result.customDeductionsRial, 3000000);
    expect(result.adjustments, hasLength(4));
    expect(result.monthEarningLines.map((PayrollLine l) => l.label),
        <String>['پاداش', 'کمک']);
    expect(result.monthDeductionLines.map((PayrollLine l) => l.label),
        <String>['وام', 'جریمه']);
    // «کمک» is not taxable: 159,000,000 - 3,000,000 - insurance.
    expect(result.taxableIncomeRial,
        159000000 - 3000000 - (156000000 * 0.07).round());
    expect(
      result.netPayRial,
      159000000 -
          result.insuranceEmployeeRial -
          result.taxRial -
          3000000,
    );
  });

  test('displayed lines, totals and net agree with benefit, deduction, mission and overtime mode', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, regular: 8, overtimeMinutes: 140)],
      missions: <Mission>[
        Mission(
          startDate: days[5],
          endDate: days[5],
          destination: 'شیراز',
          createdAt: DateTime(2025, 1, 1),
        ),
      ],
      overtimeMode: 'fixed_hourly',
      fixedOvertimeHourlyRate: 100000,
      adjustments: <MonthlyAdjustment>[
        benefit('پاداش', 5000000),
        deduction('وام', 2000000),
      ],
    );

    expect(result.overtimeMode, 'fixed_hourly');
    expect(result.overtimePayRial, 233333);
    expect(result.missionPayRial, 3000000);
    expect(result.customDeductionsRial, 2000000);
    expect(
      result.earningLines.any((PayrollLine line) =>
          line.label == 'پاداش' && line.amountRial == 5000000),
      isTrue,
    );
    expect(
      result.earningLines.any((PayrollLine line) =>
          line.label == 'اضافه‌کاری' && line.amountRial == 233333),
      isTrue,
    );
    expect(
      result.earningLines.any((PayrollLine line) =>
          line.label == 'کمک‌هزینه ماموریت' && line.amountRial == 3000000),
      isTrue,
    );
    expect(
      result.deductionLines.any((PayrollLine line) =>
          line.label == 'وام' && line.amountRial == 2000000),
      isTrue,
    );

    final int earningsSum = result.earningLines.fold<int>(
        0, (int sum, PayrollLine line) => sum + line.amountRial);
    final int deductionsSum = result.deductionLines.fold<int>(
        0, (int sum, PayrollLine line) => sum + line.amountRial);
    expect(earningsSum, result.earningLinesTotalRial);
    expect(earningsSum, result.grossEarningsRial);
    expect(deductionsSum, result.deductionLinesTotalRial);
    expect(deductionsSum, result.totalDeductionsRial);
    expect(result.netPayRial,
        result.grossEarningsRial - result.totalDeductionsRial);
    // 151,000,000 base package + 233,333 overtime + 3,000,000 mission + 5,000,000 benefit.
    expect(result.grossEarningsRial, 159233333);
  });

  test('adjustments survive a snapshot round trip and old snapshots are empty',
      () {
    final List<MonthlyAdjustment> adjustments = <MonthlyAdjustment>[
      benefit('پاداش', 5000000),
      deduction('وام', 2000000),
    ];
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      adjustments: adjustments,
      computedAt: DateTime(2025, 1, 1),
    );
    final MonthlyCalc saved = MonthlyCalc(
      monthKey: month.key,
      monthStart: month.firstDay,
      lawVersionId: 1,
      lawVersionLabel: 'test',
      parameters: baseParameters(),
      result: result,
      computedAt: result.computedAt,
    );
    final MonthlyCalc restored = MonthlyCalc.fromDbMap(saved.toDbMap());

    expect(restored.result.adjustments, hasLength(2));
    expect(restored.result.adjustments[0].name, 'پاداش');
    expect(restored.result.adjustments[0].kind, AdjustmentKind.benefit);
    expect(restored.result.adjustments[0].amountRial, 5000000);
    expect(restored.result.adjustments[1].name, 'وام');
    expect(restored.result.adjustments[1].kind, AdjustmentKind.deduction);
    expect(restored.result.customDeductionsRial, 2000000);
    expect(restored.result.netPayRial, result.netPayRial);

    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'netPayRial': 145000000,
    };
    final PayrollResult old = PayrollResult.fromJson(oldJson);
    expect(old.adjustments, isEmpty);
    expect(old.customDeductionsRial, 0);
    expect(old.totalDeductionsRial, 0);
    expect(old.netPayRial, 145000000);
  });

  test('month sections separate rule lines from month benefits', () {
    final LawParameters params = baseParameters().copyWith(
      marriageAllowanceRial: 10000000,
      fixedBenefit1Name: 'حق مسکن ویژه',
      fixedBenefit1AmountRial: 15000000,
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      isMarried: true,
      adjustments: <MonthlyAdjustment>[
        benefit('پاداش', 5000000),
        deduction('وام', 2000000),
      ],
    );

    expect(
      result.regularEarningLines.any((PayrollLine line) =>
          line.key == 'marriage' ||
          line.key == 'fixedBenefit1' ||
          line.label == 'پاداش'),
      isFalse,
    );
    expect(
      result.monthEarningLines
          .map((PayrollLine line) => line.label)
          .toList(),
      <String>['حق تاهل', 'حق مسکن ویژه', 'پاداش'],
    );
    expect(
      result.monthDeductionLines
          .map((PayrollLine line) => line.label)
          .toList(),
      <String>['وام'],
    );
    expect(
      result.regularDeductionLines
          .any((PayrollLine line) => line.label == 'وام'),
      isFalse,
    );
    expect(result.earningLines.length,
        result.regularEarningLines.length + result.monthEarningLines.length);
    expect(result.deductionLines.length,
        result.regularDeductionLines.length + result.monthDeductionLines.length);
  });

  test('payroll result survives a JSON round trip', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, regular: 8, overtimeMinutes: 120, night: 1)],
      missions: const <Mission>[],
    );
    final PayrollResult copy = PayrollResult.decode(result.encode());

    expect(copy.netPayRial, result.netPayRial);
    expect(copy.grossEarningsRial, result.grossEarningsRial);
    expect(copy.overtimeHours, result.overtimeHours);
    expect(copy.computedAt, result.computedAt);
  });

  test('tax brackets are applied progressively and clamped at zero', () {
    final LawParameters params = baseParameters().copyWith(
      taxExemptionMonthlyRial: 0,
      taxBrackets: const <TaxBracket>[
        TaxBracket(upToRial: 10000000, rate: 0.10),
        TaxBracket(upToRial: 20000000, rate: 0.15),
        TaxBracket(upToRial: null, rate: 0.20),
      ],
    );
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
    );

    final int taxable = result.taxableIncomeRial;
    expect(taxable, greaterThan(20000000));
    // 10% of 10M + 15% of 10M + 20% of the rest.
    final int expected = 1000000 + 1500000 + ((taxable - 20000000) * 0.2).round();
    expect(result.taxRial, expected);
  });

  test('Jalali month keys, lengths and weekday index are stable', () {
    expect(JalaliMonth(1404, 9).key, '1404-09');
    expect(JalaliMonth.parse('1404-09'), const JalaliMonth(1404, 9));
    expect(JalaliMonth(1404, 1).length, 31);
    expect(JalaliMonth(1404, 7).length, 30);
    expect(JalaliMonth(1404, 12).length, inInclusiveRange(29, 30));
    expect(JalaliMonth(1404, 12).addMonths(1), const JalaliMonth(1405, 1));
    expect(JalaliMonth(1404, 1).addMonths(-1), const JalaliMonth(1403, 12));

    // Azar 1404 runs from 2025-11-22 to 2025-12-21.
    expect(JalaliMonth(1404, 9).lastDay, DateTime(2025, 12, 21));
    expect(JalaliMonth(1404, 9).contains(DateTime(2025, 11, 23)), isTrue);
    expect(JalaliMonth(1404, 9).contains(DateTime(2025, 12, 22)), isFalse);

    // 2025-03-21 is Nowruz 1404 (Friday), so the Persian week index is 6.
    final DateTime nowruz = DateTime(2025, 3, 21);
    expect(persianWeekdayIndex(nowruz), 6);
    expect(formatWeekday(nowruz), 'جمعه');
    expect(persianWeekdayIndex(DateTime(2025, 3, 22)), 0); // شنبه
  });

  test('dates round trip through the database key format', () {
    final DateTime date = DateTime(2025, 12, 4);
    expect(dateKey(date), '2025-12-04');
    expect(parseDateKey('2025-12-04'), date);
    expect(parseDateKey('bad'), isNull);
  });
}
