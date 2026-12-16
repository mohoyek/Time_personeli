import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/law_version.dart';
import 'package:time_personeli/models/monthly_adjustment.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/attendance_service.dart';
import 'package:time_personeli/services/month_payroll_service.dart';

/// Month flow tests against a real (temporary) SQLite file: settings changes
/// and snapshot rules are checked end to end.
void main() {
  late Directory tempDir;
  late AppDatabase database;
  late Repository repository;
  late MonthPayrollService service;
  const JalaliMonth month = JalaliMonth(1404, 9);

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_month_');
    database = await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
    repository = Repository(database);
    service = MonthPayrollService(repository);
    await repository.insertLawVersion(
      LawVersion(
        label: 'قانون کار آزمایشی',
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: LawParameters.initial().copyWith(
          baseMonthlySalaryRial: 120000000,
          housingAllowanceRial: 0,
          foodAllowanceRial: 0,
          standardDailyHours: 8,
          taxExemptionMonthlyRial: 0,
        ),
        createdAt: DateTime(2025, 3, 21),
      ),
    );
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<void> saveDay(int index, {int overtimeMinutes = 0}) async {
    await repository.upsertWorkDay(
      WorkDay(
        date: month.days[index],
        regularHours: 8,
        overtimeMinutes: overtimeMinutes,
        updatedAt: DateTime(2025, 1, 1),
      ),
    );
  }

  test('changing the overtime mode after saving keeps the saved month',
      () async {
    await repository.saveSettings(
      const AppSettings(
        overtimeMode: OvertimeMode.fixedHourly,
        fixedOvertimeHourlyRate: 100000,
      ),
    );
    await saveDay(1, overtimeMinutes: 140);

    final MonthlyCalc saved = await service.calculateAndSave(month);
    expect(saved.result.overtimeMode, 'fixed_hourly');
    expect(saved.result.fixedOvertimeHourlyRateRial, 100000);
    expect(saved.result.overtimePayRial, 233333);

    // The user switches back to the law mode later.
    await repository.saveSettings(
      const AppSettings(overtimeMode: OvertimeMode.law),
    );

    final MonthlyCalc? stored = await service.saved(month);
    expect(stored, isNotNull);
    expect(stored!.result.overtimeMode, 'fixed_hourly');
    expect(stored.result.fixedOvertimeHourlyRateRial, 100000);
    expect(stored.result.overtimePayRial, 233333);

    // A live preview follows the current settings; the saved snapshot does not.
    final PayrollResult live = await service.calculate(month);
    expect(live.overtimeMode, 'law');
    expect(live.overtimePayRial, ((140 / 60) * 500000 * 1.4).round());

    final MonthlyCalc? stillSaved = await service.saved(month);
    expect(stillSaved!.result.overtimePayRial, 233333);
  });

  test('recalculating a saved month writes the new mode', () async {
    await saveDay(1, overtimeMinutes: 140);
    await service.calculateAndSave(month);

    await repository.saveSettings(
      const AppSettings(
        overtimeMode: OvertimeMode.fixedHourly,
        fixedOvertimeHourlyRate: 100000,
      ),
    );
    final MonthlyCalc recalculated = await service.calculateAndSave(month);
    expect(recalculated.result.overtimeMode, 'fixed_hourly');
    expect(recalculated.result.overtimePayRial, 233333);
  });

  MonthlyAdjustment newAdjustment({
    AdjustmentKind kind = AdjustmentKind.benefit,
    String name = 'پاداش',
    int amountRial = 5000000,
    bool insurable = true,
    bool taxable = true,
    String yearMonth = '1404-09',
    String note = '',
  }) =>
      MonthlyAdjustment(
        yearMonth: yearMonth,
        kind: kind,
        name: name,
        amountRial: amountRial,
        insurable: insurable,
        taxable: taxable,
        note: note,
        createdAt: 0,
      );

  test('a custom adjustment belongs only to its own month', () async {
    await repository.insertMonthlyAdjustment(newAdjustment(name: 'پاداش'));
    await repository.insertMonthlyAdjustment(
      newAdjustment(name: 'وام ماه بعد', kind: AdjustmentKind.deduction,
          yearMonth: '1404-10'),
    );

    final MonthlyCalc saved = await service.calculateAndSave(month);
    expect(saved.result.adjustments, hasLength(1));
    expect(saved.result.adjustments.single.name, 'پاداش');
    // Base 120,000,000 + benefit 5,000,000 (housing and food are 0 here).
    expect(saved.result.grossEarningsRial, 125000000);
  });

  test('deleting an adjustment disappears after recalculation', () async {
    final int id = await repository.insertMonthlyAdjustment(
      newAdjustment(
        kind: AdjustmentKind.deduction,
        name: 'وام',
        amountRial: 2000000,
        insurable: false,
        taxable: false,
      ),
    );
    final MonthlyCalc saved = await service.calculateAndSave(month);
    expect(saved.result.adjustments, hasLength(1));
    expect(saved.result.customDeductionsRial, 2000000);

    await repository.deleteMonthlyAdjustment(id);

    // The saved snapshot keeps its old numbers until it is recalculated.
    final MonthlyCalc? stillSaved = await service.saved(month);
    expect(stillSaved!.result.adjustments, hasLength(1));
    expect(stillSaved.result.customDeductionsRial, 2000000);
    expect(stillSaved.result.netPayRial, saved.result.netPayRial);

    // A live calculation already sees the deletion.
    final PayrollResult live = await service.calculate(month);
    expect(live.adjustments, isEmpty);
    expect(live.customDeductionsRial, 0);

    // Recalculation and save updates the snapshot.
    final MonthlyCalc recalculated = await service.calculateAndSave(month);
    expect(recalculated.result.adjustments, isEmpty);
    expect(recalculated.result.customDeductionsRial, 0);
    expect(recalculated.result.netPayRial,
        greaterThan(saved.result.netPayRial));
  });

  test('snapshot keeps its adjustments after recalculation with new rules',
      () async {
    await repository.insertMonthlyAdjustment(
      newAdjustment(name: 'پاداش', amountRial: 5000000),
    );
    await repository.insertMonthlyAdjustment(
      newAdjustment(
        kind: AdjustmentKind.deduction,
        name: 'وام',
        amountRial: 2000000,
        insurable: false,
        taxable: false,
      ),
    );
    final MonthlyCalc first = await service.calculateAndSave(month);
    expect(first.result.adjustments, hasLength(2));
    expect(first.result.baseSalaryRial, 120000000);

    // A new rule version starts on the same day with a doubled base salary,
    // so it is the newest version for this month.
    await repository.insertLawVersion(
      LawVersion(
        label: 'قانون کار جدید',
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: LawParameters.initial().copyWith(
          baseMonthlySalaryRial: 240000000,
          housingAllowanceRial: 0,
          foodAllowanceRial: 0,
          standardDailyHours: 8,
          taxExemptionMonthlyRial: 0,
        ),
        createdAt: DateTime(2025, 3, 22),
      ),
    );

    final MonthlyCalc second = await service.calculateAndSave(month);
    expect(second.result.baseSalaryRial, 240000000);
    expect(second.result.adjustments, hasLength(2));
    expect(second.result.adjustments[0].name, 'پاداش');
    expect(second.result.adjustments[0].amountRial, 5000000);
    expect(second.result.adjustments[1].name, 'وام');
    expect(second.result.adjustments[1].kind, AdjustmentKind.deduction);
    expect(second.result.customDeductionsRial, 2000000);
    expect(second.result.grossEarningsRial, 245000000);

    final MonthlyCalc? stored = await service.saved(month);
    expect(stored!.lawVersionLabel, 'قانون کار جدید');
    expect(stored.result.adjustments, hasLength(2));
    expect(stored.result.netPayRial, second.result.netPayRial);
  });

  test('full month snapshot keeps every new feature after changes', () async {
    await repository.insertLawVersion(
      LawVersion(
        label: 'قانون کامل',
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: LawParameters.initial().copyWith(
          baseMonthlySalaryRial: 120000000,
          housingAllowanceRial: 0,
          foodAllowanceRial: 0,
          standardDailyHours: 8,
          taxExemptionMonthlyRial: 0,
          marriageAllowanceRial: 10000000,
          marriageAllowanceInsurable: true,
          marriageAllowanceTaxable: true,
          fixedBenefit1Name: 'حق مسکن',
          fixedBenefit1AmountRial: 15000000,
          fixedBenefit1Insurable: true,
          fixedBenefit1Taxable: true,
          fixedBenefit2Name: 'بن کارگری',
          fixedBenefit2AmountRial: 10000000,
          fixedBenefit2Insurable: false,
          fixedBenefit2Taxable: true,
        ),
        createdAt: DateTime(2025, 3, 21),
      ),
    );
    await repository.saveSettings(
      const AppSettings(
        overtimeMode: OvertimeMode.fixedHourly,
        fixedOvertimeHourlyRate: 100000,
        isMarried: true,
      ),
    );
    await saveDay(1, overtimeMinutes: 140);
    await repository.insertMonthlyAdjustment(
      newAdjustment(name: 'پاداش', amountRial: 5000000),
    );
    await repository.insertMonthlyAdjustment(
      newAdjustment(
        kind: AdjustmentKind.deduction,
        name: 'وام',
        amountRial: 2000000,
        insurable: false,
        taxable: false,
      ),
    );

    final MonthlyCalc saved = await service.calculateAndSave(month);
    expect(saved.result.overtimeMode, 'fixed_hourly');
    expect(saved.result.overtimePayRial, 233333);
    expect(saved.result.isMarried, isTrue);
    expect(saved.result.marriageAllowanceRial, 10000000);
    expect(saved.result.fixedBenefits, hasLength(2));
    expect(saved.result.adjustments, hasLength(2));
    expect(saved.result.customDeductionsRial, 2000000);
    // 120,000,000 + overtime 233,333 + marriage 10,000,000
    // + fixed 15,000,000 + fixed 10,000,000 + custom 5,000,000.
    expect(saved.result.grossEarningsRial, 160233333);
    // Fixed benefit 2 is not insurable: 120,000,000 + 233,333 + 10,000,000
    // + 15,000,000 + 5,000,000.
    expect(saved.result.insuranceBaseRial, 150233333);
    final int expectedInsurance = (150233333 * 0.07).round();
    expect(saved.result.insuranceEmployeeRial, expectedInsurance);
    expect(saved.result.taxableIncomeRial, 160233333 - expectedInsurance);
    expect(
      saved.result.netPayRial,
      160233333 - expectedInsurance - saved.result.taxRial - 2000000,
    );

    // Change the mode, add a new rule version and delete both adjustments.
    await repository.saveSettings(
      const AppSettings(overtimeMode: OvertimeMode.law),
    );
    await repository.insertLawVersion(
      LawVersion(
        label: 'قانون تازه',
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: LawParameters.initial().copyWith(
          baseMonthlySalaryRial: 240000000,
          housingAllowanceRial: 0,
          foodAllowanceRial: 0,
        ),
        createdAt: DateTime(2025, 3, 22),
      ),
    );
    for (final MonthlyAdjustment entry
        in await repository.monthlyAdjustments(month.key)) {
      await repository.deleteMonthlyAdjustment(entry.id!);
    }

    // The saved snapshot still has its own rules, mode, benefits and entries.
    final MonthlyCalc? stored = await service.saved(month);
    expect(stored, isNotNull);
    expect(stored!.lawVersionLabel, 'قانون کامل');
    expect(stored.parameters.baseMonthlySalaryRial, 120000000);
    expect(stored.parameters.marriageAllowanceRial, 10000000);
    expect(stored.parameters.fixedBenefit1AmountRial, 15000000);
    expect(stored.result.overtimeMode, 'fixed_hourly');
    expect(stored.result.overtimePayRial, 233333);
    expect(stored.result.isMarried, isTrue);
    expect(stored.result.marriageAllowanceRial, 10000000);
    expect(stored.result.fixedBenefits, hasLength(2));
    expect(stored.result.adjustments, hasLength(2));
    expect(stored.result.grossEarningsRial, 160233333);
    expect(stored.result.netPayRial, saved.result.netPayRial);
  });
}
