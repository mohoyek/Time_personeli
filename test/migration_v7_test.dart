import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/app_info.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/models/work_interval.dart';

/// Section 7: schema 7 migration from a version 6 database.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_v7_');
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
    'paidLeaveDays': 1,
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

  Future<void> createVersion6(String path) async {
    final Database db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 6,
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
      'parameters': '{}',
      'note': '',
      'created_at': '2025-03-21T00:00:00.000',
      'updated_at': '',
    });
    await db.insert('monthly_calcs', <String, Object?>{
      'month_key': '1404-09',
      'month_start': '2025-11-22',
      'law_version_id': lawId,
      'law_version_label': 'نسخه قدیمی',
      'parameters': '{}',
      'result': jsonEncode(oldResult),
      'computed_at': '2025-12-01T10:00:00.000',
    });
    // Legacy floating row: clock-in 08:00, clock-out 17:00.
    await db.insert('work_days', <String, Object?>{
      'date': '2025-12-02',
      'regular_hours': 0.0,
      'overtime_minutes': 0,
      'night_hours': 0.0,
      'is_holiday': 0,
      'leave_type': null,
      'mission_id': null,
      'note': 'شناور قدیمی',
      'clock_in_minutes': 480,
      'clock_out_minutes': 1020,
      'break_minutes': 60,
      'updated_at': '2025-12-02T18:00:00.000',
    });
    // Manual row without clocks must not create an interval.
    await db.insert('work_days', <String, Object?>{
      'date': '2025-12-03',
      'regular_hours': 8.0,
      'overtime_minutes': 0,
      'night_hours': 0.0,
      'is_holiday': 0,
      'leave_type': null,
      'mission_id': null,
      'note': 'دستی',
      'clock_in_minutes': null,
      'clock_out_minutes': null,
      'break_minutes': null,
      'updated_at': '2025-12-03T18:00:00.000',
    });
    await db.insert('settings', <String, Object?>{
      'key': 'annual_leave_days',
      'value': '30',
    });
    await db.close();
  }

  test('legacy clock row becomes one interval and old month is unchanged',
      () async {
    final String path = p.join(tempDir.path, 'v6.db');
    await createVersion6(path);

    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);
    final Repository repository = Repository(database);

    expect(AppInfo.schemaVersion, 7);

    // Interval created from clock_in/clock_out.
    final List<WorkInterval> intervals =
        await repository.intervalsOn(DateTime(2025, 12, 2));
    expect(intervals, hasLength(1));
    expect(intervals.single.startMinutes, 480);
    expect(intervals.single.endMinutes, 1020);
    expect(intervals.single.rawMinutes, 540);

    // The manual row has no interval.
    expect(
      await repository.intervalsOn(DateTime(2025, 12, 3)),
      isEmpty,
    );

    // The day loaded through the repository uses the new interval and break.
    final WorkDay? day = await repository.workDayOn(DateTime(2025, 12, 2));
    expect(day, isNotNull);
    expect(day!.intervals, hasLength(1));
    expect(day.breakMinutes, 60);
    expect(day.displayWorkedMinutes(fallbackBreakMinutes: 0), 480);
    // Legacy columns stay in the table untouched.
    final List<Map<String, Object?>> info =
        await database.db.rawQuery('PRAGMA table_info(work_days)');
    expect(
      info.map((Map<String, Object?> row) => row['name'] as String),
      containsAll(<String>['clock_in_minutes', 'clock_out_minutes']),
    );

    // Existing saved month keeps its exact JSON and numbers.
    final MonthlyCalc? calc = await repository.monthlyCalc('1404-09');
    expect(calc, isNotNull);
    expect(calc!.lawVersionLabel, 'نسخه قدیمی');
    final PayrollResult result = calc.result;
    expect(result.overtimeMinutes, 140);
    expect(result.overtimePayRial, 1633333);
    expect(result.grossEarningsRial, 152633333);
    expect(result.netPayRial, 141949000);
    expect(result.unpaidLeaveDeductionRial, 0);
    // New snapshot fields default to 0 on the old snapshot.
    expect(result.monthlyRequiredMinutes, 0);
    expect(result.workingDaysCount, 0);
    expect(result.dailyRequiredMinutes, 0);

    final List<Map<String, Object?>> rows = await database.db.query(
      'monthly_calcs',
      where: 'month_key = ?',
      whereArgs: <Object?>['1404-09'],
    );
    final Map<String, dynamic> rawStored = jsonDecode(
      rows.single['result'] as String,
    ) as Map<String, dynamic>;
    expect(rawStored['netPayRial'], 141949000);
    expect(rawStored.containsKey('monthly_required_minutes'), isFalse);

    // Existing annual leave value is not overwritten by the migration.
    expect(
      await repository.readSetting('annual_leave_days'),
      '30',
    );

    // Running the migrations again is safe and creates no duplicate interval.
    await AppDatabase.migrate(database.db, 6, 7);
    await AppDatabase.migrate(database.db, 1, 7);
    expect(
      await repository.intervalsOn(DateTime(2025, 12, 2)),
      hasLength(1),
    );
    expect(
      await repository.intervalsOn(DateTime(2025, 12, 3)),
      isEmpty,
    );
    final List<Map<String, Object?>> countRows = await database.db
        .rawQuery('SELECT COUNT(*) AS c FROM work_intervals');
    final int intervalCount = countRows.single['c']! as int;
    expect(intervalCount, 1);
    final MonthlyCalc? stillOld = await repository.monthlyCalc('1404-09');
    expect(stillOld!.result.netPayRial, 141949000);
    expect(await repository.readSetting('annual_leave_days'), '30');
  });

  test('fresh database has the work_intervals table and schema 7', () async {
    final String path = p.join(tempDir.path, 'fresh.db');
    final AppDatabase database = await AppDatabase.open(path: path);
    addTearDown(database.close);
    final List<Map<String, Object?>> info =
        await database.db.rawQuery('PRAGMA table_info(work_intervals)');
    final List<String> columns = info
        .map((Map<String, Object?> row) => row['name'] as String)
        .toList(growable: false);
    expect(
      columns,
      <String>[
        'id',
        'work_date',
        'start_minutes',
        'end_minutes',
        'created_at',
      ],
    );
    expect(AppInfo.schemaVersion, 7);
  });
}
