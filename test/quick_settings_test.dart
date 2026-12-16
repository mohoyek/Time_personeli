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
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/attendance_service.dart';
import 'package:time_personeli/services/month_payroll_service.dart';

/// Quick settings change only the settings rows; a saved month snapshot must
/// keep its exact numbers.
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
    tempDir = Directory.systemTemp.createTempSync('time_personeli_quick_');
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

  test('quick settings toggles save at once and do not mutate saved months',
      () async {
    await repository.upsertWorkDay(
      WorkDay(
        date: month.days[1],
        regularHours: 8,
        overtimeMinutes: 140,
        updatedAt: DateTime(2025, 1, 1),
      ),
    );
    final MonthlyCalc saved = await service.calculateAndSave(month);
    final int net = saved.result.netPayRial;
    final int overtime = saved.result.overtimePayRial;

    // The same three changes the Quick settings sheet applies.
    await repository.saveSettings(
      const AppSettings(
        isMarried: true,
        workEntryMode: WorkEntryMode.attendance,
        overtimeMode: OvertimeMode.fixedHourly,
        fixedOvertimeHourlyRate: 100000,
      ),
    );
    final AppSettings loaded = await repository.loadSettings();
    expect(loaded.isMarried, isTrue);
    expect(loaded.workEntryMode, WorkEntryMode.attendance);
    expect(loaded.overtimeMode, OvertimeMode.fixedHourly);

    final MonthlyCalc? stored = await repository.monthlyCalc(month.key);
    expect(stored, isNotNull);
    expect(stored!.result.netPayRial, net);
    expect(stored.result.overtimePayRial, overtime);
    expect(stored.result.overtimeMode, 'law');
    expect(stored.result.isMarried, isFalse);
  });
}
