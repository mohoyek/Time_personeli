import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/app_info.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';

/// Section 4: schema 8 (shift_type) migration and idempotency.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_v8_');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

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
    'nightHours': 4.0,
    'holidayHours': 0.0,
    'dailyRateRial': 4000000,
    'hourlyRateRial': 500000,
    'baseSalaryRial': 120000000,
    'seniorityPayRial': 0,
    'housingAllowanceRial': 9000000,
    'foodAllowanceRial': 22000000,
    'overtimePayRial': 1633333,
    'nightShiftPayRial': 700000,
    'holidayPayRial': 0,
    'missionPayRial': 0,
    'otherEarningsRial': 0,
    'grossEarningsRial': 153333333,
    'insuranceEmployeeRial': 10733333,
    'insuranceEmployerRial': 35266666,
    'insuranceBaseRial': 153333333,
    'taxableIncomeRial': 0,
    'taxRial': 0,
    'unpaidLeaveDeductionRial': 0,
    'otherDeductionsRial': 0,
    'netPayRial': 142600000,
  };

  Future<void> createVersion7(String path) async {
    final Map<String, dynamic> oldParameters =
        LawParameters.initial().toJson()
          ..remove('shift_work_enabled')
          ..remove('shift_work_morning_rate')
          ..remove('shift_work_evening_rate')
          ..remove('shift_work_night_rate');
    final Database db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 7,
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
          await db.execute('''
            CREATE TABLE work_intervals (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              work_date TEXT NOT NULL,
              start_minutes INTEGER NOT NULL,
              end_minutes INTEGER NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE monthly_adjustments (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              year_month TEXT NOT NULL,
              kind TEXT NOT NULL,
              name TEXT NOT NULL,
              amount INTEGER NOT NULL DEFAULT 0,
              is_insurable INTEGER NOT NULL DEFAULT 0,
              is_taxable INTEGER NOT NULL DEFAULT 0,
              note TEXT,
              created_at INTEGER NOT NULL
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
      'overtime_minutes': 0,
      'night_hours': 4.0,
      'is_holiday': 0,
      'leave_type': null,
      'mission_id': null,
      'note': 'روز قدیمی با شب‌کاری',
      'clock_in_minutes': null,
      'clock_out_minutes': null,
      'break_minutes': null,
      'updated_at': '2025-12-02T18:00:00.000',
    });
    await db.close();
  }

  Future<List<String>> columns(AppDatabase database, String table) async {
    final List<Map<String, Object?>> info =
        await database.db.rawQuery('PRAGMA table_info($table)');
    return info
        .map((Map<String, Object?> row) => row['name'] as String)
        .toList(growable: false);
  }

  test('version 7 migrates to 8, adds shift_type and keeps old data', () async {
    final String path = p.join(tempDir.path, 'v7.db');
    await createVersion7(path);

    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);
    final Repository repository = Repository(database);

    expect(AppInfo.schemaVersion, 8);
    expect(await columns(database, 'work_days'), contains('shift_type'));

    // Old work day keeps its hours and night shift; shift type is null.
    final WorkDay? oldDay = await repository.workDayOn(DateTime(2025, 12, 2));
    expect(oldDay, isNotNull);
    expect(oldDay!.regularHours, 8);
    expect(oldDay.nightHours, 4);
    expect(oldDay.shiftType, isNull);
    expect(oldDay.note, 'روز قدیمی با شب‌کاری');

    // Old saved month keeps its numbers, including legacy night shift pay.
    final MonthlyCalc? calc = await repository.monthlyCalc('1404-09');
    expect(calc, isNotNull);
    final PayrollResult result = calc!.result;
    expect(result.nightHours, 4);
    expect(result.nightShiftPayRial, 700000);
    expect(result.grossEarningsRial, 153333333);
    expect(result.netPayRial, 142600000);
    expect(result.shiftWorkEnabled, isFalse);
    expect(result.shiftWorkPayRial, 0);
    expect(result.shiftWorkDays, isEmpty);
    expect(calc.parameters.shiftWorkEnabled, isFalse);
    expect(calc.parameters.shiftWorkMorningRate, 0);
    expect(calc.parameters.nightShiftExtraRate, 0.35);

    // The stored JSON is untouched: no new keys were written to the old row.
    final List<Map<String, Object?>> rows = await database.db.query(
      'monthly_calcs',
      where: 'month_key = ?',
      whereArgs: <Object?>['1404-09'],
    );
    final Map<String, dynamic> rawStored = jsonDecode(
      rows.single['result'] as String,
    ) as Map<String, dynamic>;
    expect(rawStored.containsKey('shift_work_enabled'), isFalse);
    expect(rawStored['nightShiftPayRial'], 700000);
    expect(rawStored['netPayRial'], 142600000);

    // New rows can store shift_type and read it back.
    await repository.upsertWorkDay(
      WorkDay(
        date: DateTime(2025, 12, 3),
        regularHours: 8,
        shiftType: ShiftType.morning,
        updatedAt: DateTime(2025, 12, 3, 18),
      ),
    );
    final WorkDay? newDay = await repository.workDayOn(DateTime(2025, 12, 3));
    expect(newDay!.shiftType, ShiftType.morning);

    // Running the migration steps again is safe and keeps user data.
    await AppDatabase.migrate(database.db, 7, 8);
    await AppDatabase.migrate(database.db, 1, 8);
    expect(await columns(database, 'work_days'), contains('shift_type'));
    final WorkDay? stillNew =
        await repository.workDayOn(DateTime(2025, 12, 3));
    expect(stillNew!.shiftType, ShiftType.morning);
    final WorkDay? stillOld =
        await repository.workDayOn(DateTime(2025, 12, 2));
    expect(stillOld!.shiftType, isNull);
    final MonthlyCalc? stillOldCalc = await repository.monthlyCalc('1404-09');
    expect(stillOldCalc!.result.netPayRial, 142600000);
    expect(stillOldCalc.result.nightShiftPayRial, 700000);
    final List<Map<String, Object?>> countRows =
        await database.db.rawQuery('SELECT COUNT(*) AS c FROM work_days');
    expect(countRows.single['c'], 2);
  });

  test('fresh database has schema 8 and the shift_type column', () async {
    final String path = p.join(tempDir.path, 'fresh.db');
    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);

    expect(AppInfo.schemaVersion, 8);
    expect(await columns(database, 'work_days'), contains('shift_type'));
  });
}
