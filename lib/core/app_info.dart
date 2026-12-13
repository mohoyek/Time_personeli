/// App-wide constants.
///
/// Keep the schema version in sync with `AppDatabase.schemaVersion`.
class AppInfo {
  AppInfo._();

  static const String appName = 'کارکرد و حقوق';
  static const String appNameEn = 'Time Personeli';
  static const String version = '1.0.0';
  static const int buildNumber = 1;
  static const int schemaVersion = 1;

  /// Backup file naming prefix. Files sort lexicographically by time.
  static const String backupPrefix = 'time_personeli_backup_';

  /// Number of automatic backups to keep.
  static const int keepAutoBackups = 10;

  /// Default monthly divisor for base salary (Iranian labour law: 30 days).
  static const int defaultDailyDivisor = 30;

  /// Standard daily working hours (law: 7.33 hours).
  static const double defaultDailyHours = 7.33;
}
