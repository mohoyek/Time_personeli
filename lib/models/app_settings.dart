import 'dart:convert';

/// Which theme the user picked. Stored as a text value in `settings`.
enum AppThemeMode { system, light, dark }

/// User settings. Stored as key/value rows in the `settings` table.
class AppSettings {
  const AppSettings({
    this.fullName = '',
    this.jobTitle = '',
    this.workplace = '',
    this.personnelCode = '',
    this.insuranceNumber = '',
    this.backupFolder = '',
    this.autoBackupEnabled = true,
    this.lastAutoBackupDate = '',
    this.safetyBackupPath = '',
    this.undoRestorePath = '',
    this.printNote = '',
    this.printCopies = 1,
    this.themeMode = AppThemeMode.system,
  });

  final String fullName;
  final String jobTitle;
  final String workplace;
  final String personnelCode;
  final String insuranceNumber;

  // Backup
  final String backupFolder;
  final bool autoBackupEnabled;
  final String lastAutoBackupDate;
  final String safetyBackupPath;
  final String undoRestorePath;

  // Print
  final String printNote;
  final int printCopies;

  // Appearance
  final AppThemeMode themeMode;

  String get displayName => fullName.trim().isEmpty ? 'نام کاربر' : fullName;

  AppSettings copyWith({
    String? fullName,
    String? jobTitle,
    String? workplace,
    String? personnelCode,
    String? insuranceNumber,
    String? backupFolder,
    bool? autoBackupEnabled,
    String? lastAutoBackupDate,
    String? safetyBackupPath,
    String? undoRestorePath,
    String? printNote,
    int? printCopies,
    AppThemeMode? themeMode,
  }) =>
      AppSettings(
        fullName: fullName ?? this.fullName,
        jobTitle: jobTitle ?? this.jobTitle,
        workplace: workplace ?? this.workplace,
        personnelCode: personnelCode ?? this.personnelCode,
        insuranceNumber: insuranceNumber ?? this.insuranceNumber,
        backupFolder: backupFolder ?? this.backupFolder,
        autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
        lastAutoBackupDate:
            lastAutoBackupDate ?? this.lastAutoBackupDate,
        safetyBackupPath: safetyBackupPath ?? this.safetyBackupPath,
        undoRestorePath: undoRestorePath ?? this.undoRestorePath,
        printNote: printNote ?? this.printNote,
        printCopies: printCopies ?? this.printCopies,
        themeMode: themeMode ?? this.themeMode,
      );

  Map<String, String> toKeyValue() => <String, String>{
        'full_name': fullName,
        'job_title': jobTitle,
        'workplace': workplace,
        'personnel_code': personnelCode,
        'insurance_number': insuranceNumber,
        'backup_folder': backupFolder,
        'auto_backup_enabled': autoBackupEnabled ? '1' : '0',
        'last_auto_backup_date': lastAutoBackupDate,
        'safety_backup_path': safetyBackupPath,
        'undo_restore_path': undoRestorePath,
        'print_note': printNote,
        'print_copies': printCopies.toString(),
        'theme_mode': themeMode.name,
      };

  factory AppSettings.fromKeyValue(Map<String, String> map) => AppSettings(
        fullName: map['full_name'] ?? '',
        jobTitle: map['job_title'] ?? '',
        workplace: map['workplace'] ?? '',
        personnelCode: map['personnel_code'] ?? '',
        insuranceNumber: map['insurance_number'] ?? '',
        backupFolder: map['backup_folder'] ?? '',
        autoBackupEnabled: (map['auto_backup_enabled'] ?? '1') == '1',
        lastAutoBackupDate: map['last_auto_backup_date'] ?? '',
        safetyBackupPath: map['safety_backup_path'] ?? '',
        undoRestorePath: map['undo_restore_path'] ?? '',
        printNote: map['print_note'] ?? '',
        printCopies: int.tryParse(map['print_copies'] ?? '') ?? 1,
        themeMode: _parseThemeMode(map['theme_mode']),
      );

  static AppThemeMode _parseThemeMode(String? value) {
    for (final AppThemeMode mode in AppThemeMode.values) {
      if (mode.name == value) return mode;
    }
    return AppThemeMode.system;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'fullName': fullName,
        'jobTitle': jobTitle,
        'workplace': workplace,
        'personnelCode': personnelCode,
        'insuranceNumber': insuranceNumber,
        'backupFolder': backupFolder,
        'autoBackupEnabled': autoBackupEnabled,
        'lastAutoBackupDate': lastAutoBackupDate,
        'safetyBackupPath': safetyBackupPath,
        'undoRestorePath': undoRestorePath,
        'printNote': printNote,
        'printCopies': printCopies,
        'themeMode': themeMode.name,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        fullName: (json['fullName'] as String?) ?? '',
        jobTitle: (json['jobTitle'] as String?) ?? '',
        workplace: (json['workplace'] as String?) ?? '',
        personnelCode: (json['personnelCode'] as String?) ?? '',
        insuranceNumber: (json['insuranceNumber'] as String?) ?? '',
        backupFolder: (json['backupFolder'] as String?) ?? '',
        autoBackupEnabled: (json['autoBackupEnabled'] as bool?) ?? true,
        lastAutoBackupDate: (json['lastAutoBackupDate'] as String?) ?? '',
        safetyBackupPath: (json['safetyBackupPath'] as String?) ?? '',
        undoRestorePath: (json['undoRestorePath'] as String?) ?? '',
        printNote: (json['printNote'] as String?) ?? '',
        printCopies: (json['printCopies'] as num?)?.toInt() ?? 1,
        themeMode: _parseThemeMode(json['themeMode'] as String?),
      );

  String encode() => jsonEncode(toJson());

  factory AppSettings.decode(String source) =>
      AppSettings.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
