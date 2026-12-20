/// App-wide constants.
///
/// Keep the schema version in sync with `AppDatabase.schemaVersion`.
class AppInfo {
  AppInfo._();

  /// User-visible display name. The Dart package, the Flutter project name
  /// and the Android application id stay `time_personeli`.
  static const String appName = 'حقوق چی';
  static const String appNameEn = 'Time Personeli';
  static const String version = '1.0.0';
  static const int buildNumber = 1;

  /// 2 = adds the appearance (theme mode) setting. See `AppDatabase._migrate`.
  /// 3 = adds `law_versions.updated_at` for in-place rule edits.
  /// 4 = overtime is stored as integer minutes (`work_days.overtime_minutes`).
  /// 5 = attendance mode: clock-in/out and break minutes, plus its settings.
  /// 6 = per-month custom adjustments table and the overtime-mode/marriage
  ///     settings (see `AppDatabase.migrate`).
  /// 7 = floating `work_intervals` table, legacy clock migration and the
  ///     annual leave setting default.
  /// 8 = `work_days.shift_type` for shift work (نوبت‌کاری).
  static const int schemaVersion = 8;

  /// Backup file naming prefix. Files sort lexicographically by time.
  static const String backupPrefix = 'time_personeli_backup_';

  /// Number of automatic backups to keep.
  static const int keepAutoBackups = 10;

  /// Default monthly divisor for base salary (Iranian labour law: 30 days).
  static const int defaultDailyDivisor = 30;

  /// Standard daily working hours (law: 7.33 hours).
  static const double defaultDailyHours = 7.33;
}
