import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/app_info.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/work_day.dart';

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
    expect(AppInfo.schemaVersion, greaterThanOrEqualTo(4));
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
  });
}
