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
}
