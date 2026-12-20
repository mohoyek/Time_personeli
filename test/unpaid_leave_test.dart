import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/law_version.dart';
import 'package:time_personeli/models/mission.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/models/work_interval.dart';
import 'package:time_personeli/services/month_payroll_service.dart';
import 'package:time_personeli/services/payroll_service.dart';

/// Section 5: unpaid leave deduction, base reduction and net consistency.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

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
    LeaveType? leave,
    double regular = 0,
    int overtimeMinutes = 0,
    List<WorkInterval>? intervals,
  }) =>
      WorkDay(
        date: days[index],
        regularHours: regular,
        overtimeMinutes: overtimeMinutes,
        leaveType: leave,
        intervals: intervals ?? const <WorkInterval>[],
        updatedAt: DateTime(2025, 1, 1),
      );

  test('one unpaid day deducts exactly one daily wage', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(1, leave: LeaveType.unpaid)],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    // 120,000,000 / 30 = 4,000,000 per day.
    expect(result.dailyRateRial, 4000000);
    expect(result.unpaidLeaveDays, 1);
    expect(result.unpaidLeaveDeductionRial, 4000000);
    expect(
      result.deductionLines.any((PayrollLine line) =>
          line.key == 'unpaidLeave' &&
          line.label.contains('کسور مرخصی بدون حقوق') &&
          line.label.contains('۱ روز') &&
          line.amountRial == 4000000),
      isTrue,
    );
  });

  test('multiple unpaid days multiply the daily wage', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        day(0, leave: LeaveType.unpaid),
        day(1, leave: LeaveType.unpaid),
        day(2, leave: LeaveType.unpaid),
        day(3, leave: LeaveType.sick),
        day(4, leave: LeaveType.paid),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    expect(result.unpaidLeaveDays, 3);
    expect(result.unpaidLeaveDeductionRial, 12000000);
    // Sick and entitled paid leave do not add to the unpaid deduction.
    expect(result.paidLeaveDays, 2);
  });

  test('insurance and tax bases are reduced by the unpaid amount', () {
    final PayrollResult withoutUnpaid = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: const <WorkDay>[],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    final PayrollResult withUnpaid = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        day(0, leave: LeaveType.unpaid),
        day(1, leave: LeaveType.unpaid),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    final int unpaid = 2 * 4000000;
    expect(withUnpaid.unpaidLeaveDeductionRial, unpaid);
    // Displayed gross is the same earning package; bases use earned pay only.
    expect(withUnpaid.grossEarningsRial, withoutUnpaid.grossEarningsRial);
    expect(
      withUnpaid.insuranceBaseRial,
      withoutUnpaid.insuranceBaseRial - unpaid,
    );
    expect(
      withUnpaid.insuranceEmployeeRial,
      ((withoutUnpaid.insuranceBaseRial - unpaid) * 0.07).round(),
    );
    expect(
      withUnpaid.insuranceEmployerRial,
      ((withoutUnpaid.insuranceBaseRial - unpaid) * 0.23).round(),
    );
    expect(
      withUnpaid.taxableIncomeRial,
      withoutUnpaid.grossEarningsRial -
          unpaid -
          withUnpaid.insuranceEmployeeRial,
    );
    expect(withUnpaid.taxRial, lessThan(withoutUnpaid.taxRial));
  });

  test('bases are clamped at zero when the unpaid amount is larger', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters().copyWith(
        baseMonthlySalaryRial: 0,
        housingAllowanceRial: 0,
        foodAllowanceRial: 0,
      ),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, leave: LeaveType.unpaid)],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    expect(result.unpaidLeaveDeductionRial, 0);
    expect(result.insuranceBaseRial, 0);
    expect(result.taxableIncomeRial, 0);
    expect(result.insuranceEmployeeRial, 0);
    expect(result.taxRial, 0);
  });

  test('displayed rows, totals and net agree with unpaid leave', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        day(0, leave: LeaveType.unpaid),
        day(1, leave: LeaveType.unpaid),
        day(2, regular: 8, overtimeMinutes: 120),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    expect(result.earningLinesTotalRial, result.grossEarningsRial);
    expect(result.deductionLinesTotalRial, result.totalDeductionsRial);
    expect(result.deductionLinesTotalRial, result.deductionLines.fold<int>(
      0,
      (int sum, PayrollLine line) => sum + line.amountRial,
    ));
    expect(
      result.netPayRial,
      result.grossEarningsRial - result.totalDeductionsRial,
    );
    expect(
      result.deductionLines.any((PayrollLine line) =>
          line.key == 'unpaidLeave' && line.amountRial == 8000000),
      isTrue,
    );
  });

  test('unpaid leave is not applied when the rule disables it', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: baseParameters().copyWith(deductUnpaidLeave: false),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[day(0, leave: LeaveType.unpaid)],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    expect(result.unpaidLeaveDays, 1);
    expect(result.unpaidLeaveDeductionRial, 0);
  });

  test('old snapshot keeps its stored unpaid deduction numbers', () {
    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'unpaidLeaveDays': 1,
      'unpaidLeaveDeductionRial': 4000000,
      'insuranceBaseRial': 147000000,
      'insuranceEmployeeRial': 10290000,
      'taxRial': 5000000,
      'grossEarningsRial': 151000000,
      'netPayRial': 131710000,
    };
    final PayrollResult parsed = PayrollResult.fromJson(oldJson);
    expect(parsed.unpaidLeaveDeductionRial, 4000000);
    expect(parsed.insuranceBaseRial, 147000000);
    expect(parsed.insuranceEmployeeRial, 10290000);
    expect(parsed.taxRial, 5000000);
    expect(parsed.netPayRial, 131710000);
  });

  group('month payroll service manual and floating', () {
    late Directory tempDir;
    late AppDatabase database;
    late Repository repository;
    late MonthPayrollService monthService;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('time_personeli_unpaid_');
      database =
          await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
      repository = Repository(database);
      monthService = MonthPayrollService(repository);
      await repository.insertLawVersion(
        LawVersion(
          label: 'قانون آزمایشی',
          effectiveFrom: DateTime(2025, 3, 21),
          parameters: baseParameters(),
          createdAt: DateTime(2025, 3, 21),
        ),
      );
    });

    tearDown(() async {
      await database.close();
      tempDir.deleteSync(recursive: true);
    });

    test('manual unpaid day deducts one daily wage', () async {
      await repository.upsertWorkDay(
        WorkDay(
          date: days[1],
          leaveType: LeaveType.unpaid,
          updatedAt: DateTime(2025, 1, 1),
        ),
      );
      final PayrollResult result = await monthService.calculate(month);
      expect(result.unpaidLeaveDays, 1);
      expect(result.unpaidLeaveDeductionRial, 4000000);
      expect(result.netPayRial,
          result.grossEarningsRial - result.totalDeductionsRial);
    });

    test('floating unpaid day deducts the same daily wage', () async {
      final DateTime date = days[2];
      final List<WorkInterval> intervals = <WorkInterval>[
        WorkInterval(
          workDate: date,
          startMinutes: 8 * 60,
          endMinutes: 12 * 60,
          createdAt: DateTime(2025, 1, 1),
        ),
        WorkInterval(
          workDate: date,
          startMinutes: 13 * 60,
          endMinutes: 17 * 60,
          createdAt: DateTime(2025, 1, 1),
        ),
      ];
      await repository.saveWorkDayWithIntervals(
        WorkDay(
          date: date,
          leaveType: LeaveType.unpaid,
          breakMinutes: 30,
          intervals: intervals,
          updatedAt: DateTime(2025, 1, 1),
        ),
        intervals,
      );
      final PayrollResult result = await monthService.calculate(month);
      expect(result.unpaidLeaveDays, 1);
      expect(result.unpaidLeaveDeductionRial, 4000000);
      expect(result.earningLinesTotalRial, result.grossEarningsRial);
      expect(result.deductionLinesTotalRial, result.totalDeductionsRial);
      expect(result.netPayRial,
          result.grossEarningsRial - result.totalDeductionsRial);
    });

    test('a mixed manual and floating month counts both unpaid days',
        () async {
      await repository.upsertWorkDay(
        WorkDay(
          date: days[1],
          leaveType: LeaveType.unpaid,
          updatedAt: DateTime(2025, 1, 1),
        ),
      );
      final DateTime date = days[2];
      final List<WorkInterval> intervals = <WorkInterval>[
        WorkInterval(
          workDate: date,
          startMinutes: 8 * 60,
          endMinutes: 12 * 60,
          createdAt: DateTime(2025, 1, 1),
        ),
      ];
      await repository.saveWorkDayWithIntervals(
        WorkDay(
          date: date,
          leaveType: LeaveType.unpaid,
          intervals: intervals,
          updatedAt: DateTime(2025, 1, 1),
        ),
        intervals,
      );
      final PayrollResult result = await monthService.calculate(month);
      expect(result.unpaidLeaveDays, 2);
      expect(result.unpaidLeaveDeductionRial, 8000000);
    });
  });
}
