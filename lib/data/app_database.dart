import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/app_info.dart';

/// Owns the single local SQLite file of the app.
///
/// The file is created on first start, migrated with plain SQL and can be
/// closed/reopened so a restore can replace it while the app keeps running.
class AppDatabase {
  AppDatabase._(this._database, this.path);

  Database _database;
  final String path;

  Database get db => _database;

  static const String fileName = 'time_personeli.db';

  /// Opens (or creates) the database. When [path] is given it is used as is,
  /// which keeps tests independent from the platform folders.
  static Future<AppDatabase> open({String? path}) async {
    final String dbPath =
        path ?? p.join(await getDatabasesPath(), fileName);
    final Database database = await _openDatabase(dbPath);
    return AppDatabase._(database, dbPath);
  }

  static Future<Database> _openDatabase(String dbPath) {
    return openDatabase(
      dbPath,
      version: AppInfo.schemaVersion,
      onConfigure: (Database db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (Database db, int version) async {
        await _createSchema(db);
      },
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        // Migrations are additive. Schema version 1 is the MVP baseline.
        await migrate(db, oldVersion, newVersion);
      },
      onDowngrade: (Database db, int oldVersion, int newVersion) async {
        // Only reached when the user restores a backup from a newer app
        // version and confirms the warning. Nothing is dropped: the extra
        // tables and columns simply stay unread by this app version.
      },
    );
  }

  Future<void> close() async {
    await _database.close();
  }

  /// Reopens the same file. Used after a restore replaces the database file.
  Future<void> reopen() async {
    _database = await _openDatabase(path);
  }

  /// True when the file exists and is non-empty.
  bool get fileExists {
    final File file = File(path);
    return file.existsSync() && file.lengthSync() > 0;
  }

  static Future<void> _createSchema(Database db) async {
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
        shift_type TEXT,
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
    await db.execute(
        'CREATE INDEX idx_work_intervals_date ON work_intervals(work_date)');
    await db.execute('CREATE INDEX idx_work_days_date ON work_days(date)');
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
    await db.execute('CREATE INDEX idx_missions_range ON missions(start_date, end_date)');
    await db.execute('CREATE INDEX idx_monthly_month ON monthly_calcs(month_key)');
    await db.execute(
        'CREATE INDEX idx_monthly_adjustments_month ON monthly_adjustments(year_month)');
  }

  /// Runs the schema upgrades from [oldVersion] to [newVersion].
  ///
  /// Public so tests can run the same steps twice and prove that every step
  /// is safe to repeat. Each step checks the current shape first.
  static Future<void> migrate(
      Database db, int oldVersion, int newVersion) async {
    // Future schema changes go here, each guarded by its version.

    if (oldVersion < 2) {
      // Schema 2 adds the appearance setting (system / light / dark). The
      // `settings` table is key/value, so no column is added: the default row
      // is written once so an existing user starts on "system" (follow the
      // device). A user who already has a value keeps it; `AppSettings` also
      // falls back to "system" when the key is missing.
      await db.insert(
        'settings',
        <String, Object?>{'key': 'theme_mode', 'value': 'system'},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    if (oldVersion < 3) {
      // Schema 3 adds `law_versions.updated_at`, so an edit that only changes
      // a rule can keep its id and still show when it was last changed.
      if (!await _columnExists(db, 'law_versions', 'updated_at')) {
        await db.execute(
          "ALTER TABLE law_versions ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''",
        );
      }
    }

    if (oldVersion < 4) {
      // Schema 4 stores overtime as whole minutes. The table is rebuilt instead
      // of running ALTER TABLE ... DROP COLUMN, because older Android SQLite
      // builds do not support DROP COLUMN. The old hours column is dropped
      // after its values are copied and rounded to the nearest minute.
      final bool hasHours = await _columnExists(db, 'work_days', 'overtime_hours');
      final bool hasMinutes =
          await _columnExists(db, 'work_days', 'overtime_minutes');
      if (hasHours && !hasMinutes) {
        await db.execute('''
          CREATE TABLE work_days_v4 (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date TEXT NOT NULL UNIQUE,
            regular_hours REAL NOT NULL DEFAULT 0,
            overtime_minutes INTEGER NOT NULL DEFAULT 0,
            night_hours REAL NOT NULL DEFAULT 0,
            is_holiday INTEGER NOT NULL DEFAULT 0,
            leave_type TEXT,
            mission_id INTEGER REFERENCES missions(id) ON DELETE SET NULL,
            note TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          INSERT INTO work_days_v4 (
            id, date, regular_hours, overtime_minutes, night_hours,
            is_holiday, leave_type, mission_id, note, updated_at
          )
          SELECT
            id, date, regular_hours,
            CAST(ROUND(overtime_hours * 60) AS INTEGER), night_hours,
            is_holiday, leave_type, mission_id, note, updated_at
          FROM work_days
        ''');
        await db.execute('DROP TABLE work_days');
        await db.execute('ALTER TABLE work_days_v4 RENAME TO work_days');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_work_days_date ON work_days(date)',
        );
      }
    }

    if (oldVersion < 5) {
      // Schema 5 adds the attendance mode: clock-in / clock-out times and the
      // per-day break. Null means "no clock times", so every existing manual
      // row keeps working unchanged.
      if (!await _columnExists(db, 'work_days', 'clock_in_minutes')) {
        await db.execute('ALTER TABLE work_days ADD COLUMN clock_in_minutes INTEGER');
      }
      if (!await _columnExists(db, 'work_days', 'clock_out_minutes')) {
        await db.execute(
            'ALTER TABLE work_days ADD COLUMN clock_out_minutes INTEGER');
      }
      if (!await _columnExists(db, 'work_days', 'break_minutes')) {
        await db.execute('ALTER TABLE work_days ADD COLUMN break_minutes INTEGER');
      }

      final Map<String, String> defaults = <String, String>{
        'work_entry_mode': 'manual',
        'daily_required_minutes': '480',
        'monthly_required_minutes': '10560',
        'default_break_minutes': '0',
        'overtime_basis': 'daily',
      };
      for (final MapEntry<String, String> entry in defaults.entries) {
        await db.insert(
          'settings',
          <String, Object?>{'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }

    if (oldVersion < 6) {
      // Schema 6 adds per-month custom benefits and deductions and the
      // overtime-mode / marriage settings. Rule fields for marriage and fixed
      // benefits live inside `law_versions.parameters` JSON; older parameter
      // or snapshot JSON simply decodes them as 0 / the documented defaults.
      // Existing work_days and monthly_calcs rows are not touched.
      await db.execute('''
        CREATE TABLE IF NOT EXISTS monthly_adjustments (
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
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_monthly_adjustments_month '
        'ON monthly_adjustments(year_month)',
      );

      final Map<String, String> defaults = <String, String>{
        'overtime_mode': 'law',
        'fixed_overtime_hourly_rate': '0',
        'is_married': '0',
      };
      for (final MapEntry<String, String> entry in defaults.entries) {
        await db.insert(
          'settings',
          <String, Object?>{'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }

    if (oldVersion < 7) {
      // Schema 7 adds floating work intervals. Existing clock-in/out rows are
      // copied once; the old clock columns stay in `work_days` untouched.
      // Running this step again inserts nothing because of NOT EXISTS.
      await db.execute('''
        CREATE TABLE IF NOT EXISTS work_intervals (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          work_date TEXT NOT NULL,
          start_minutes INTEGER NOT NULL,
          end_minutes INTEGER NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_work_intervals_date '
        'ON work_intervals(work_date)',
      );
      await db.execute('''
        INSERT INTO work_intervals (
          work_date, start_minutes, end_minutes, created_at
        )
        SELECT
          w.date, w.clock_in_minutes, w.clock_out_minutes, w.updated_at
        FROM work_days w
        WHERE w.clock_in_minutes IS NOT NULL
          AND w.clock_out_minutes IS NOT NULL
          AND NOT EXISTS (
            SELECT 1 FROM work_intervals i WHERE i.work_date = w.date
          )
      ''');
      await db.insert(
        'settings',
        <String, Object?>{'key': 'annual_leave_days', 'value': '26'},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    if (oldVersion < 8) {
      // Schema 8 adds the shift-work type to work_days. Old rows stay null
      // (no shift work). The guard makes the step safe to run twice.
      if (!await _columnExists(db, 'work_days', 'shift_type')) {
        await db.execute('ALTER TABLE work_days ADD COLUMN shift_type TEXT');
      }
    }
  }

  /// True when [table] already has [column]. Used to keep a migration safe to
  /// run twice.
  static Future<bool> _columnExists(
    Database db,
    String table,
    String column,
  ) async {
    final List<Map<String, Object?>> info =
        await db.rawQuery('PRAGMA table_info($table)');
    for (final Map<String, Object?> row in info) {
      if (row['name'] == column) return true;
    }
    return false;
  }
}
