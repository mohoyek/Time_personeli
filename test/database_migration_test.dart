import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/app_info.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/law_version.dart';
import 'package:time_personeli/models/monthly_adjustment.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/attendance_service.dart';

/// Brings an old (schema 1) database file up to the current schema and checks
/// that no work value is lost.
void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_migrate_');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  /// The schema as it was in version 1 (overtime stored as hours).
  Future<void> createVersion1(String path) async {
    final Database db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database db, int version) async {
          await db.execute('''
            CREATE TABLE law_versions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              label TEXT NOT NULL,
              effective_from TEXT NOT NULL,
              parameters TEXT NOT NULL,
              note TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE missions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              start_date TEXT NOT NULL,
              end_date TEXT NOT NULL,
              destination TEXT NOT NULL,
              days INTEGER NOT NULL,
              allowance_per_day_rial INTEGER,
              note TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE work_days (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              date TEXT NOT NULL UNIQUE,
              regular_hours REAL NOT NULL DEFAULT 0,
              overtime_hours REAL NOT NULL DEFAULT 0,
              night_hours REAL NOT NULL DEFAULT 0,
              is_holiday INTEGER NOT NULL DEFAULT 0,
              leave_type TEXT,
              mission_id INTEGER REFERENCES missions(id) ON DELETE SET NULL,
              note TEXT NOT NULL DEFAULT '',
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE monthly_calcs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              month_key TEXT NOT NULL UNIQUE,
              month_start TEXT NOT NULL,
              law_version_id INTEGER NOT NULL,
              law_version_label TEXT NOT NULL,
              parameters TEXT NOT NULL,
              result TEXT NOT NULL,
              computed_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE settings (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
          await db.execute(
              'CREATE INDEX idx_work_days_date ON work_days(date)');
        },
      ),
    );
    await db.insert('work_days', <String, Object?>{
      'date': '2025-12-02',
      'regular_hours': 8.0,
      'overtime_hours': 2.5,
      'night_hours': 1.0,
      'is_holiday': 0,
      'leave_type': null,
      'mission_id': null,
      'note': 'روز قدیمی',
      'updated_at': '2025-12-02T18:00:00.000',
    });
    await db.insert('work_days', <String, Object?>{
      'date': '2025-12-03',
      'regular_hours': 8.0,
      'overtime_hours': 0.3333333,
      'night_hours': 0.0,
      'is_holiday': 0,
      'leave_type': null,
      'mission_id': null,
      'note': '',
      'updated_at': '2025-12-03T18:00:00.000',
    });
    await db.close();
  }

  /// The schema as it was before schema 6 (no monthly_adjustments table and
  /// no overtime-mode / marriage settings). Includes one saved month with a
  /// pre-change snapshot and one old rule version.
  Future<void> createVersion5WithOldMonth(String path) async {
    final Map<String, dynamic> oldParameters =
        LawParameters.initial().toJson()
          ..remove('marriage_allowance')
          ..remove('marriage_allowance_insurable')
          ..remove('marriage_allowance_taxable')
          ..remove('fixed_benefit_1_name')
          ..remove('fixed_benefit_1_amount')
          ..remove('fixed_benefit_1_insurable')
          ..remove('fixed_benefit_1_taxable')
          ..remove('fixed_benefit_2_name')
          ..remove('fixed_benefit_2_amount')
          ..remove('fixed_benefit_2_insurable')
          ..remove('fixed_benefit_2_taxable');
    final Map<String, dynamic> oldResult = <String, dynamic>{
      'monthKey': '1404-09',
      'ruleVersionLabel': 'نسخه قدیمی',
      'computedAt': '2025-12-01T10:00:00.000',
      'workedDays': 20,
      'missionDays': 0,
      'paidLeaveDays': 0,
      'unpaidLeaveDays': 0,
      'regularHours': 160.0,
      'overtimeMinutes': 140,
      'dailyBasisOvertimeMinutes': 140,
      'monthlyBasisOvertimeMinutes': 140,
      'overtimeBasis': 'daily',
      'overtimeHours': 2.33,
      'nightHours': 0.0,
      'holidayHours': 0.0,
      'dailyRateRial': 4000000,
      'hourlyRateRial': 500000,
      'baseSalaryRial': 120000000,
      'seniorityPayRial': 0,
      'housingAllowanceRial': 9000000,
      'foodAllowanceRial': 22000000,
      'overtimePayRial': 1633333,
      'nightShiftPayRial': 0,
      'holidayPayRial': 0,
      'missionPayRial': 0,
      'otherEarningsRial': 0,
      'grossEarningsRial': 152633333,
      'insuranceEmployeeRial': 10684333,
      'insuranceEmployerRial': 35105666,
      'insuranceBaseRial': 152633333,
      'taxableIncomeRial': 0,
      'taxRial': 0,
      'unpaidLeaveDeductionRial': 0,
      'otherDeductionsRial': 0,
      'netPayRial': 141949000,
    };

    final Database db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (Database db, int version) async {
          await db.execute('''
            CREATE TABLE law_versions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              label TEXT NOT NULL,
              effective_from TEXT NOT NULL,
              parameters TEXT NOT NULL,
              note TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL DEFAULT ''
            )
          ''');
          await db.execute('''
            CREATE TABLE missions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              start_date TEXT NOT NULL,
              end_date TEXT NOT NULL,
              destination TEXT NOT NULL,
              days INTEGER NOT NULL,
              allowance_per_day_rial INTEGER,
              note TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE work_days (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              date TEXT NOT NULL UNIQUE,
              regular_hours REAL NOT NULL DEFAULT 0,
              overtime_minutes INTEGER NOT NULL DEFAULT 0,
              night_hours REAL NOT NULL DEFAULT 0,
              is_holiday INTEGER NOT NULL DEFAULT 0,
              leave_type TEXT,
              mission_id INTEGER REFERENCES missions(id) ON DELETE SET NULL,
              note TEXT NOT NULL DEFAULT '',
              clock_in_minutes INTEGER,
              clock_out_minutes INTEGER,
              break_minutes INTEGER,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE monthly_calcs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              month_key TEXT NOT NULL UNIQUE,
              month_start TEXT NOT NULL,
              law_version_id INTEGER NOT NULL,
              law_version_label TEXT NOT NULL,
              parameters TEXT NOT NULL,
              result TEXT NOT NULL,
              computed_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE settings (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        },
      ),
    );
    final int lawId = await db.insert('law_versions', <String, Object?>{
      'label': 'نسخه قدیمی',
      'effective_from': '2025-03-21',
      'parameters': jsonEncode(oldParameters),
      'note': '',
      'created_at': '2025-03-21T00:00:00.000',
      'updated_at': '',
    });
    await db.insert('law_versions', <String, Object?>{
      'label': 'نسخه قدیمی دوم',
      'effective_from': '2025-09-23',
      'parameters': jsonEncode(oldParameters),
      'note': '',
      'created_at': '2025-09-23T00:00:00.000',
      'updated_at': '',
    });
    await db.insert('monthly_calcs', <String, Object?>{
      'month_key': '1404-09',
      'month_start': '2025-11-22',
      'law_version_id': lawId,
      'law_version_label': 'نسخه قدیمی',
      'parameters': jsonEncode(oldParameters),
      'result': jsonEncode(oldResult),
      'computed_at': '2025-12-01T10:00:00.000',
    });
    await db.insert('work_days', <String, Object?>{
      'date': '2025-12-02',
      'regular_hours': 8.0,
      'overtime_minutes': 140,
      'night_hours': 0.0,
      'is_holiday': 0,
      'leave_type': null,
      'mission_id': null,
      'note': 'روز قبل از مهاجرت',
      'clock_in_minutes': null,
      'clock_out_minutes': null,
      'break_minutes': null,
      'updated_at': '2025-12-02T18:00:00.000',
    });
    final Map<String, String> settings = <String, String>{
      'theme_mode': 'system',
      'work_entry_mode': 'manual',
      'daily_required_minutes': '480',
      'monthly_required_minutes': '10560',
      'default_break_minutes': '0',
      'overtime_basis': 'daily',
    };
    for (final MapEntry<String, String> entry in settings.entries) {
      await db.insert(
        'settings',
        <String, Object?>{'key': entry.key, 'value': entry.value},
      );
    }
    await db.close();
  }

  Future<List<String>> columns(AppDatabase database, String table) async {
    final List<Map<String, Object?>> info =
        await database.db.rawQuery('PRAGMA table_info($table)');
    return info
        .map((Map<String, Object?> row) => row['name'] as String)
        .toList(growable: false);
  }

  test('version 1 database migrates hours to minutes without data loss',
      () async {
    final String path = p.join(tempDir.path, 'old.db');
    await createVersion1(path);

    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);
    final Repository repository = Repository(database);

    final WorkDay? first = await repository.workDayOn(DateTime(2025, 12, 2));
    expect(first, isNotNull);
    // 2.5 hours -> 150 minutes.
    expect(first!.overtimeMinutes, 150);
    expect(first.regularHours, 8);
    expect(first.nightHours, 1);
    expect(first.note, 'روز قدیمی');

    final WorkDay? second = await repository.workDayOn(DateTime(2025, 12, 3));
    // 0.3333 hours rounds to 20 minutes.
    expect(second!.overtimeMinutes, 20);

    final List<String> workDayColumns = await columns(database, 'work_days');
    expect(workDayColumns, contains('overtime_minutes'));
    expect(workDayColumns, isNot(contains('overtime_hours')));
    expect(workDayColumns, contains('clock_in_minutes'));
    expect(workDayColumns, contains('clock_out_minutes'));
    expect(workDayColumns, contains('break_minutes'));

    final List<String> lawColumns = await columns(database, 'law_versions');
    expect(lawColumns, contains('updated_at'));

    final List<Map<String, Object?>> settings =
        await database.db.query('settings');
    final Map<String, String> settingsMap = <String, String>{
      for (final Map<String, Object?> row in settings)
        row['key'] as String: row['value'] as String,
    };
    expect(settingsMap['theme_mode'], 'system');
    expect(settingsMap['work_entry_mode'], 'manual');
    expect(settingsMap['daily_required_minutes'], '480');
    expect(settingsMap['monthly_required_minutes'], '10560');
    expect(settingsMap['default_break_minutes'], '0');
    expect(settingsMap['overtime_basis'], 'daily');
    expect(settingsMap['overtime_mode'], 'law');
    expect(settingsMap['fixed_overtime_hourly_rate'], '0');
    expect(settingsMap['is_married'], '0');

    final List<String> adjustmentColumns =
        await columns(database, 'monthly_adjustments');
    expect(
      adjustmentColumns,
      <String>[
        'id',
        'year_month',
        'kind',
        'name',
        'amount',
        'is_insurable',
        'is_taxable',
        'note',
        'created_at',
      ],
    );

    // The new schema still accepts writes through the model.
    await repository.upsertWorkDay(
      WorkDay(
        date: DateTime(2025, 12, 4),
        regularHours: 8,
        overtimeMinutes: 45,
        updatedAt: DateTime(2025, 12, 4, 18),
      ),
    );
    final WorkDay? written = await repository.workDayOn(DateTime(2025, 12, 4));
    expect(written!.overtimeMinutes, 45);
    expect(AppInfo.schemaVersion, 7);
  });

  test('a version 5 database moves to 6 and keeps the old month untouched',
      () async {
    final String path = p.join(tempDir.path, 'v5.db');
    await createVersion5WithOldMonth(path);

    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);
    final Repository repository = Repository(database);

    // New table exists with the specified columns.
    expect(
      await columns(database, 'monthly_adjustments'),
      <String>[
        'id',
        'year_month',
        'kind',
        'name',
        'amount',
        'is_insurable',
        'is_taxable',
        'note',
        'created_at',
      ],
    );

    // New settings keys exist with their defaults; old keys stay.
    final List<Map<String, Object?>> settingRows =
        await database.db.query('settings');
    final Map<String, String> settingsMap = <String, String>{
      for (final Map<String, Object?> row in settingRows)
        row['key'] as String: row['value'] as String,
    };
    expect(settingsMap['overtime_mode'], 'law');
    expect(settingsMap['fixed_overtime_hourly_rate'], '0');
    expect(settingsMap['is_married'], '0');
    expect(settingsMap['work_entry_mode'], 'manual');
    expect(settingsMap['daily_required_minutes'], '480');

    final AppSettings settings = await repository.loadSettings();
    expect(settings.overtimeMode, OvertimeMode.law);
    expect(settings.fixedOvertimeHourlyRate, 0);
    expect(settings.isMarried, isFalse);

    // Old rule versions decode the new fields as defaults and keep old values.
    final List<LawVersion> versions = await repository.lawVersions();
    expect(versions, hasLength(2));
    for (final LawVersion version in versions) {
      final LawParameters p = version.parameters;
      expect(p.baseMonthlySalaryRial, 120000000);
      expect(p.housingAllowanceRial, 9000000);
      expect(p.overtimeMultiplier, 1.4);
      expect(p.marriageAllowanceRial, 0);
      expect(p.marriageAllowanceInsurable, isTrue);
      expect(p.marriageAllowanceTaxable, isTrue);
      expect(p.fixedBenefit1Name, 'حق مسکن');
      expect(p.fixedBenefit1AmountRial, 0);
      expect(p.fixedBenefit2Name, 'بن کارگری');
      expect(p.fixedBenefit2AmountRial, 0);
    }

    // The old saved month is readable and renders exactly its old numbers.
    final MonthlyCalc? calc = await repository.monthlyCalc('1404-09');
    expect(calc, isNotNull);
    expect(calc!.lawVersionLabel, 'نسخه قدیمی');
    final PayrollResult result = calc.result;
    expect(result.monthKey, '1404-09');
    expect(result.workedDays, 20);
    expect(result.regularHours, 160);
    expect(result.overtimeMinutes, 140);
    expect(result.overtimePayRial, 1633333);
    expect(result.grossEarningsRial, 152633333);
    expect(result.insuranceEmployeeRial, 10684333);
    expect(result.netPayRial, 141949000);
    // New snapshot fields default to 0 / false / empty.
    expect(result.overtimeMode, 'law');
    expect(result.fixedOvertimeHourlyRateRial, 0);
    expect(result.isMarried, isFalse);
    expect(result.marriageAllowanceRial, 0);
    expect(result.fixedBenefits, isEmpty);
    expect(result.adjustments, isEmpty);
    expect(result.customDeductionsRial, 0);
    // The snapshot parameters keep the old values and default the new ones.
    expect(calc.parameters.baseMonthlySalaryRial, 120000000);
    expect(calc.parameters.marriageAllowanceRial, 0);
    expect(calc.parameters.fixedBenefit1AmountRial, 0);
    expect(calc.parameters.fixedBenefit2AmountRial, 0);
    expect(calc.parameters.overtimeMultiplier, 1.4);

    // Existing work days are untouched.
    final WorkDay? day = await repository.workDayOn(DateTime(2025, 12, 2));
    expect(day, isNotNull);
    expect(day!.regularHours, 8);
    expect(day.overtimeMinutes, 140);
    expect(day.note, 'روز قبل از مهاجرت');

    // The new table accepts rows after the migration.
    final int id = await repository.insertMonthlyAdjustment(
      MonthlyAdjustment(
        yearMonth: '1404-09',
        kind: AdjustmentKind.benefit,
        name: 'پاداش',
        amountRial: 1000000,
        createdAt: 1,
      ),
    );
    expect(id, greaterThan(0));
    expect(await repository.monthlyAdjustments('1404-09'), hasLength(1));
  });

  test('migration 6 is safe to run twice and keeps user data', () async {
    final String path = p.join(tempDir.path, 'v5_twice.db');
    await createVersion5WithOldMonth(path);
    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);
    final Repository repository = Repository(database);

    await repository.saveSettings(
      const AppSettings(
        overtimeMode: OvertimeMode.fixedHourly,
        fixedOvertimeHourlyRate: 250000,
        isMarried: true,
      ),
    );
    await repository.insertMonthlyAdjustment(
      MonthlyAdjustment(
        yearMonth: '1404-09',
        kind: AdjustmentKind.deduction,
        name: 'وام',
        amountRial: 3000000,
        insurable: false,
        taxable: false,
        createdAt: 1,
      ),
    );

    // Running the migrations from an old version again must not fail or reset.
    await AppDatabase.migrate(database.db, 1, 6);
    await AppDatabase.migrate(database.db, 5, 6);

    final AppSettings settings = await repository.loadSettings();
    expect(settings.overtimeMode, OvertimeMode.fixedHourly);
    expect(settings.fixedOvertimeHourlyRate, 250000);
    expect(settings.isMarried, isTrue);
    expect(await repository.monthlyAdjustments('1404-09'), hasLength(1));
    final MonthlyCalc? calc = await repository.monthlyCalc('1404-09');
    expect(calc!.result.netPayRial, 141949000);
    final WorkDay? day = await repository.workDayOn(DateTime(2025, 12, 2));
    expect(day!.overtimeMinutes, 140);
  });

  test('reopening a migrated database runs no migration and keeps data',
      () async {
    final String path = p.join(tempDir.path, 'old.db');
    await createVersion1(path);

    final AppDatabase first = await AppDatabase.open(path: path);
    await first.close();
    final AppDatabase second = await AppDatabase.open(path: path);
    addTearDown(second.close);

    final Repository repository = Repository(second);
    final WorkDay? day = await repository.workDayOn(DateTime(2025, 12, 2));
    expect(day!.overtimeMinutes, 150);
  });

  test('a fresh database is created with the new schema', () async {
    final String path = p.join(tempDir.path, 'fresh.db');
    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);

    final List<String> workDayColumns = await columns(database, 'work_days');
    expect(workDayColumns, contains('overtime_minutes'));
    expect(workDayColumns, isNot(contains('overtime_hours')));
    expect(await columns(database, 'law_versions'), contains('updated_at'));
    expect(await columns(database, 'monthly_adjustments'),
        contains('year_month'));
    final AppSettings settings = await Repository(database).loadSettings();
    expect(settings.overtimeMode, OvertimeMode.law);
    expect(settings.isMarried, isFalse);
  });
}
