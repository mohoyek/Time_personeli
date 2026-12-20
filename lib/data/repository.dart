import 'package:sqflite/sqflite.dart';

import '../core/format.dart';
import '../core/payroll_requirements.dart';
import '../models/app_settings.dart';
import '../models/jalali_month.dart';
import '../models/law_parameters.dart';
import '../models/law_version.dart';
import '../models/mission.dart';
import '../models/monthly_adjustment.dart';
import '../models/monthly_calc.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import '../models/work_interval.dart';
import 'app_database.dart';

/// All database reads and writes live here. Screens never build SQL.
class Repository {
  Repository(this.appDatabase);

  final AppDatabase appDatabase;

  Database get db => appDatabase.db;

  // ---------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------

  Future<AppSettings> loadSettings() async {
    final List<Map<String, Object?>> rows = await db.query('settings');
    final Map<String, String> map = <String, String>{};
    for (final Map<String, Object?> row in rows) {
      final String? key = row['key'] as String?;
      if (key == null) continue;
      map[key] = (row['value'] as String?) ?? '';
    }
    return AppSettings.fromKeyValue(map);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final Map<String, String> values = settings.toKeyValue();
    await db.transaction((Transaction txn) async {
      for (final MapEntry<String, String> entry in values.entries) {
        await txn.insert(
          'settings',
          <String, Object?>{'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Saves one key/value row in the existing `settings` table.
  Future<void> saveSetting(String key, String value) async {
    await db.insert(
      'settings',
      <String, Object?>{'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> readSetting(String key) async {
    final List<Map<String, Object?>> rows = await db.query(
      'settings',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  /// Saves the required minutes of one Jalali month in the settings table.
  Future<void> saveMonthlyRequiredMinutes(JalaliMonth month, int minutes) =>
      saveSetting(monthlyRequiredSettingKey(month), minutes.toString());

  /// Saved required minutes of [month], or null when the month has none.
  Future<int?> readMonthlyRequiredMinutes(JalaliMonth month) async {
    final String? raw = await readSetting(monthlyRequiredSettingKey(month));
    final int? parsed = int.tryParse(raw ?? '');
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  /// Effective required minutes of [month] for display and calculation:
  /// its own saved value, else the previous month's saved value, else 176
  /// hours (10560 minutes).
  Future<int> monthlyRequiredMinutesFor(JalaliMonth month) async {
    final int? own = await readMonthlyRequiredMinutes(month);
    if (own != null) return own;
    final int? previous = await readMonthlyRequiredMinutes(month.previous);
    if (previous != null) return previous;
    return fallbackMonthlyRequiredMinutes;
  }

  // ---------------------------------------------------------------------
  // Law versions
  // ---------------------------------------------------------------------

  Future<List<LawVersion>> lawVersions() async {
    final List<Map<String, Object?>> rows = await db.query(
      'law_versions',
      orderBy: 'effective_from DESC, id DESC',
    );
    return rows.map(LawVersion.fromDbMap).toList(growable: false);
  }

  Future<LawVersion?> latestLawVersion() async {
    final List<Map<String, Object?>> rows = await db.query(
      'law_versions',
      orderBy: 'effective_from DESC, id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LawVersion.fromDbMap(rows.first);
  }

  /// Latest version whose `effective_from` is on or before [date].
  Future<LawVersion?> lawVersionEffectiveAt(DateTime date) async {
    final List<Map<String, Object?>> rows = await db.query(
      'law_versions',
      where: 'effective_from <= ?',
      whereArgs: <Object?>[dateKey(date)],
      orderBy: 'effective_from DESC, id DESC',
      limit: 1,
    );
    if (rows.isNotEmpty) return LawVersion.fromDbMap(rows.first);
    // Fall back to the oldest version so a month before the first effective
    // date can still be calculated.
    final List<Map<String, Object?>> any = await db.query(
      'law_versions',
      orderBy: 'effective_from ASC, id ASC',
      limit: 1,
    );
    if (any.isEmpty) return null;
    return LawVersion.fromDbMap(any.first);
  }

  Future<int> insertLawVersion(LawVersion version) async {
    // `copyWith(id: null)` cannot clear the id (it keeps the old value), so the
    // id is removed here to let AUTOINCREMENT pick a new one.
    final Map<String, Object?> values = version.toDbMap()..remove('id');
    return db.insert('law_versions', values);
  }

  /// True when at least one saved month uses this rule version. Such a
  /// version must never be edited in place or deleted.
  Future<bool> isLawVersionReferenced(int id) async {
    final int count = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM monthly_calcs WHERE law_version_id = ?',
            <Object?>[id],
          ),
        ) ??
        0;
    return count > 0;
  }

  /// Changes an existing row in place. Only used when the version is not part
  /// of any saved month.
  Future<void> updateLawVersion(LawVersion version) async {
    final int? id = version.id;
    if (id == null) {
      throw ArgumentError('updateLawVersion needs an id');
    }
    await db.update(
      'law_versions',
      version.copyWith(id: null).toDbMap()..remove('id'),
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteLawVersion(int id) async {
    await db.delete('law_versions', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// Creates the first rule set on a fresh install.
  Future<void> ensureSeedData() async {
    final int count = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM law_versions'),
        ) ??
        0;
    if (count > 0) return;
    final JalaliMonth now = JalaliMonth.current();
    final DateTime effectiveFrom = DateTime(
      JalaliMonth(now.year, 1).firstDay.year,
      JalaliMonth(now.year, 1).firstDay.month,
      1,
    );
    await insertLawVersion(
      LawVersion(
        label: 'قانون کار ${now.year}',
        effectiveFrom: effectiveFrom,
        parameters: LawParameters.initial(),
        note: 'نسخه پیش‌فرض؛ مقادیر را در بخش قوانین بازبینی کنید.',
        createdAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Work days
  // ---------------------------------------------------------------------

  Future<List<WorkDay>> workDaysBetween(DateTime from, DateTime to) async {
    final List<Map<String, Object?>> rows = await db.query(
      'work_days',
      where: 'date >= ? AND date <= ?',
      whereArgs: <Object?>[dateKey(from), dateKey(to)],
      orderBy: 'date ASC',
    );
    final List<WorkDay> days =
        rows.map(WorkDay.fromDbMap).toList(growable: false);
    if (days.isEmpty) return days;
    final List<WorkInterval> intervals = await intervalsBetween(from, to);
    final Map<String, List<WorkInterval>> byDate =
        <String, List<WorkInterval>>{};
    for (final WorkInterval interval in intervals) {
      byDate
          .putIfAbsent(dateKey(interval.workDate), () => <WorkInterval>[])
          .add(interval);
    }
    return days
        .map((WorkDay day) => day.copyWith(
              intervals:
                  byDate[dateKey(day.date)] ?? const <WorkInterval>[],
            ))
        .toList(growable: false);
  }

  Future<WorkDay?> workDayOn(DateTime date) async {
    final List<Map<String, Object?>> rows = await db.query(
      'work_days',
      where: 'date = ?',
      whereArgs: <Object?>[dateKey(date)],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final List<WorkInterval> intervals = await intervalsOn(date);
    return WorkDay.fromDbMap(rows.first).copyWith(intervals: intervals);
  }

  // ---------------------------------------------------------------------
  // Floating work intervals
  // ---------------------------------------------------------------------

  Future<List<WorkInterval>> intervalsOn(DateTime date) async {
    final List<Map<String, Object?>> rows = await db.query(
      'work_intervals',
      where: 'work_date = ?',
      whereArgs: <Object?>[dateKey(date)],
      orderBy: 'id ASC',
    );
    return rows.map(WorkInterval.fromDbMap).toList(growable: false);
  }

  Future<List<WorkInterval>> intervalsBetween(DateTime from, DateTime to) async {
    final List<Map<String, Object?>> rows = await db.query(
      'work_intervals',
      where: 'work_date >= ? AND work_date <= ?',
      whereArgs: <Object?>[dateKey(from), dateKey(to)],
      orderBy: 'work_date ASC, id ASC',
    );
    return rows.map(WorkInterval.fromDbMap).toList(growable: false);
  }

  /// Replaces all intervals of one day.
  Future<void> saveWorkIntervals(
    DateTime date,
    List<WorkInterval> intervals,
  ) async {
    await db.transaction((Transaction txn) async {
      await txn.delete(
        'work_intervals',
        where: 'work_date = ?',
        whereArgs: <Object?>[dateKey(date)],
      );
      for (final WorkInterval interval in intervals) {
        await txn.insert('work_intervals', <String, Object?>{
          'work_date': dateKey(date),
          'start_minutes': interval.startMinutes,
          'end_minutes': interval.endMinutes,
          'created_at': interval.createdAt.toIso8601String(),
        });
      }
    });
  }

  /// Saves one work day and replaces its intervals in one transaction.
  Future<void> saveWorkDayWithIntervals(
    WorkDay day,
    List<WorkInterval> intervals,
  ) async {
    final Map<String, Object?> values = day.copyWith(id: null).toDbMap()
      ..remove('id');
    final String key = dateKey(day.date);
    await db.transaction((Transaction txn) async {
      final List<Map<String, Object?>> existing = await txn.query(
        'work_days',
        columns: <String>['id'],
        where: 'date = ?',
        whereArgs: <Object?>[key],
        limit: 1,
      );
      if (existing.isNotEmpty && existing.first['id'] != null) {
        await txn.update(
          'work_days',
          values,
          where: 'id = ?',
          whereArgs: <Object?>[existing.first['id']],
        );
      } else {
        await txn.insert(
          'work_days',
          values,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.delete(
        'work_intervals',
        where: 'work_date = ?',
        whereArgs: <Object?>[key],
      );
      for (final WorkInterval interval in intervals) {
        await txn.insert('work_intervals', <String, Object?>{
          'work_date': key,
          'start_minutes': interval.startMinutes,
          'end_minutes': interval.endMinutes,
          'created_at': interval.createdAt.toIso8601String(),
        });
      }
    });
  }

  /// Inserts or replaces the row for one day (date is unique).
  Future<void> upsertWorkDay(WorkDay day) async {
    final Map<String, Object?> values = day.copyWith(id: null).toDbMap()
      ..remove('id');
    final WorkDay? existing = await workDayOn(day.date);
    if (existing?.id != null) {
      await db.update(
        'work_days',
        values,
        where: 'id = ?',
        whereArgs: <Object?>[existing!.id],
      );
    } else {
      await db.insert(
        'work_days',
        values,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// All work-log rows with a leave type, used by the yearly leave report.
  Future<List<WorkDay>> workDaysWithLeave() async {
    final List<Map<String, Object?>> rows = await db.query(
      'work_days',
      where: 'leave_type IS NOT NULL',
      orderBy: 'date ASC',
    );
    return rows.map(WorkDay.fromDbMap).toList(growable: false);
  }

  Future<void> deleteWorkDay(DateTime date) async {
    final String key = dateKey(date);
    await db.transaction((Transaction txn) async {
      await txn.delete(
        'work_intervals',
        where: 'work_date = ?',
        whereArgs: <Object?>[key],
      );
      await txn.delete(
        'work_days',
        where: 'date = ?',
        whereArgs: <Object?>[key],
      );
    });
  }

  // ---------------------------------------------------------------------
  // Missions
  // ---------------------------------------------------------------------

  Future<List<Mission>> allMissions() async {
    final List<Map<String, Object?>> rows = await db.query(
      'missions',
      orderBy: 'start_date DESC, id DESC',
    );
    return rows.map(Mission.fromDbMap).toList(growable: false);
  }

  /// Missions that overlap [from]..[to].
  Future<List<Mission>> missionsBetween(DateTime from, DateTime to) async {
    final List<Map<String, Object?>> rows = await db.query(
      'missions',
      where: 'start_date <= ? AND end_date >= ?',
      whereArgs: <Object?>[dateKey(to), dateKey(from)],
      orderBy: 'start_date ASC',
    );
    return rows.map(Mission.fromDbMap).toList(growable: false);
  }

  Future<int> saveMission(Mission mission) async {
    final Map<String, Object?> values = mission.toDbMap()..remove('id');
    if (mission.id == null) {
      return db.insert('missions', values);
    }
    await db.update(
      'missions',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[mission.id],
    );
    return mission.id!;
  }

  Future<void> deleteMission(int id) async {
    await db.transaction((Transaction txn) async {
      await txn.update(
        'work_days',
        <String, Object?>{'mission_id': null},
        where: 'mission_id = ?',
        whereArgs: <Object?>[id],
      );
      await txn.delete('missions', where: 'id = ?', whereArgs: <Object?>[id]);
    });
  }

  // ---------------------------------------------------------------------
  // Monthly adjustments (custom benefits and deductions)
  // ---------------------------------------------------------------------

  Future<List<MonthlyAdjustment>> monthlyAdjustments(String yearMonth) async {
    final List<Map<String, Object?>> rows = await db.query(
      'monthly_adjustments',
      where: 'year_month = ?',
      whereArgs: <Object?>[yearMonth],
      orderBy: 'id ASC',
    );
    return rows.map(MonthlyAdjustment.fromDbMap).toList(growable: false);
  }

  Future<int> insertMonthlyAdjustment(MonthlyAdjustment adjustment) async {
    final Map<String, Object?> values = adjustment.toDbMap()..remove('id');
    return db.insert('monthly_adjustments', values);
  }

  Future<void> deleteMonthlyAdjustment(int id) async {
    await db.delete(
      'monthly_adjustments',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  // ---------------------------------------------------------------------
  // Monthly calculations
  // ---------------------------------------------------------------------

  Future<MonthlyCalc?> monthlyCalc(String monthKey) async {
    final List<Map<String, Object?>> rows = await db.query(
      'monthly_calcs',
      where: 'month_key = ?',
      whereArgs: <Object?>[monthKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MonthlyCalc.fromDbMap(rows.first);
  }

  /// Saves (or replaces) the snapshot of a month. The result inside is never
  /// recalculated later; the UI only recomputes on explicit user action.
  Future<void> saveMonthlyCalc(MonthlyCalc calc) async {
    final Map<String, Object?> values = calc.toDbMap()..remove('id');
    await db.insert(
      'monthly_calcs',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMonthlyCalc(String monthKey) async {
    await db.delete(
      'monthly_calcs',
      where: 'month_key = ?',
      whereArgs: <Object?>[monthKey],
    );
  }

  // ---------------------------------------------------------------------
  // Reports and backups
  // ---------------------------------------------------------------------

  /// A compact summary used by the dashboard and the reports screen.
  Future<PayrollResult?> savedResult(String monthKey) async {
    final MonthlyCalc? calc = await monthlyCalc(monthKey);
    return calc?.result;
  }

  Future<Map<String, int>> recordCounts() async {
    Future<int> count(String table) async =>
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM $table'),
        ) ??
        0;
    return <String, int>{
      'work_days': await count('work_days'),
      'missions': await count('missions'),
      'law_versions': await count('law_versions'),
      'monthly_calcs': await count('monthly_calcs'),
    };
  }

  /// Breaks the SQLite file copy out for the backup service.
  Future<void> checkpoint() async {
    try {
      await db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // Not in WAL mode; a plain file copy is consistent.
    }
  }

  String get databasePath => appDatabase.path;

  /// Oldest saved month key (used by the reports month picker).
  Future<String?> oldestCalcMonth() async {
    final List<Map<String, Object?>> rows = await db.query(
      'monthly_calcs',
      columns: <String>['month_key'],
      orderBy: 'month_key ASC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['month_key'] as String?;
  }

  Future<List<String>> allCalcMonths() async {
    final List<Map<String, Object?>> rows = await db.query(
      'monthly_calcs',
      columns: <String>['month_key'],
      orderBy: 'month_key DESC',
    );
    return rows
        .map((Map<String, Object?> row) => row['month_key'] as String? ?? '')
        .where((String key) => key.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> closeDatabase() => appDatabase.close();
}
