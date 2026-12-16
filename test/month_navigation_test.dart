import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/month_navigation.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/services/attendance_service.dart';

/// Last-opened month restore and persistence, without a schema change.
void main() {
  const JalaliMonth fallback = JalaliMonth(1404, 9);

  test('valid stored month is restored', () {
    expect(
      monthFromSetting('1404-07', fallback: fallback),
      const JalaliMonth(1404, 7),
    );
  });

  test('missing or invalid stored month falls back to current month', () {
    expect(monthFromSetting(null, fallback: fallback), fallback);
    expect(monthFromSetting('', fallback: fallback), fallback);
    expect(monthFromSetting('abc', fallback: fallback), fallback);
    expect(monthFromSetting('1404-13', fallback: fallback), fallback);
    expect(monthFromSetting('1404', fallback: fallback), fallback);
  });

  test('navigation helpers move across the year boundary', () {
    expect(
      moveMonthBy(const JalaliMonth(1404, 12), 1),
      const JalaliMonth(1405, 1),
    );
    expect(
      moveMonthBy(const JalaliMonth(1404, 1), -1),
      const JalaliMonth(1403, 12),
    );
  });

  test('settings key/value round trip keeps last_opened_year_month', () {
    const AppSettings settings =
        AppSettings(lastOpenedYearMonth: '1404-09');
    final Map<String, String> map = settings.toKeyValue();
    expect(map['last_opened_year_month'], '1404-09');
    final AppSettings decoded = AppSettings.fromKeyValue(map);
    expect(decoded.lastOpenedYearMonth, '1404-09');
  });

  group('database persistence', () {
    late Directory tempDir;
    late AppDatabase database;
    late Repository repository;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('time_personeli_nav_');
      database = await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
      repository = Repository(database);
    });

    tearDown(() async {
      await database.close();
      tempDir.deleteSync(recursive: true);
    });

    test('saving the month writes the existing key/value settings row',
        () async {
      await repository.saveSetting(lastOpenedMonthKey, '1404-11');
      expect(await repository.readSetting(lastOpenedMonthKey), '1404-11');
      final AppSettings loaded = await repository.loadSettings();
      expect(
        monthFromSetting(loaded.lastOpenedYearMonth, fallback: fallback),
        const JalaliMonth(1404, 11),
      );
      // Only the key/value row is added; other settings keep their defaults.
      expect(loaded.themeMode, AppThemeMode.system);
      expect(loaded.workEntryMode, WorkEntryMode.manual);
    });

    test('saving settings keeps the last-opened month', () async {
      await repository.saveSetting(lastOpenedMonthKey, '1404-08');
      final AppSettings current = await repository.loadSettings();
      await repository.saveSettings(current.copyWith(isMarried: true));
      final AppSettings loaded = await repository.loadSettings();
      expect(loaded.lastOpenedYearMonth, '1404-08');
      expect(loaded.isMarried, isTrue);
    });
  });
}
