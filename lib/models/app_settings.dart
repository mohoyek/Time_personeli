import 'dart:convert';

import '../core/leave_balance.dart';
import '../services/attendance_service.dart';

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
    this.backupWarning = '',
    this.safetyBackupPath = '',
    this.undoRestorePath = '',
    this.printNote = '',
    this.printCopies = 1,
    this.themeMode = AppThemeMode.system,
    this.workEntryMode = WorkEntryMode.manual,
    this.dailyRequiredMinutes = defaultDailyRequiredMinutes,
    this.monthlyRequiredMinutes = defaultMonthlyRequiredMinutes,
    this.defaultBreakMinutes = 0,
    this.overtimeBasis = OvertimeBasis.daily,
    this.overtimeMode = OvertimeMode.law,
    this.fixedOvertimeHourlyRate = 0,
    this.isMarried = false,
    this.annualLeaveDays = defaultAnnualLeaveDays,
  });

  /// 8 hours.
  static const int defaultDailyRequiredMinutes = 480;

  /// 176 hours.
  static const int defaultMonthlyRequiredMinutes = 10560;

  final String fullName;
  final String jobTitle;
  final String workplace;
  final String personnelCode;
  final String insuranceNumber;

  // Backup
  final String backupFolder;
  final bool autoBackupEnabled;
  final String lastAutoBackupDate;

  /// Persian notice shown when the selected folder was not writable and the
  /// app fell back to the default backup folder.
  final String backupWarning;
  final String safetyBackupPath;
  final String undoRestorePath;

  // Print
  final String printNote;
  final int printCopies;

  // Appearance
  final AppThemeMode themeMode;

  // Attendance
  final WorkEntryMode workEntryMode;
  final int dailyRequiredMinutes;
  final int monthlyRequiredMinutes;
  final int defaultBreakMinutes;
  final OvertimeBasis overtimeBasis;

  // Overtime pricing

  /// `law` keeps the rule-based formula; `fixedHourly` pays a fixed rate.
  final OvertimeMode overtimeMode;

  /// Rial per overtime hour, used when [overtimeMode] is `fixedHourly`.
  final int fixedOvertimeHourlyRate;

  /// When true, the marriage allowance from the rules is added to gross pay.
  final bool isMarried;

  /// Annual leave entitlement in days, used by the leave report.
  final int annualLeaveDays;

  String get displayName => fullName.trim().isEmpty ? 'نام کاربر' : fullName;

  bool get usesAttendance => workEntryMode == WorkEntryMode.attendance;

  AppSettings copyWith({
    String? fullName,
    String? jobTitle,
    String? workplace,
    String? personnelCode,
    String? insuranceNumber,
    String? backupFolder,
    bool? autoBackupEnabled,
    String? lastAutoBackupDate,
    String? backupWarning,
    String? safetyBackupPath,
    String? undoRestorePath,
    String? printNote,
    int? printCopies,
    AppThemeMode? themeMode,
    WorkEntryMode? workEntryMode,
    int? dailyRequiredMinutes,
    int? monthlyRequiredMinutes,
    int? defaultBreakMinutes,
    OvertimeBasis? overtimeBasis,
    OvertimeMode? overtimeMode,
    int? fixedOvertimeHourlyRate,
    bool? isMarried,
    int? annualLeaveDays,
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
        backupWarning: backupWarning ?? this.backupWarning,
        safetyBackupPath: safetyBackupPath ?? this.safetyBackupPath,
        undoRestorePath: undoRestorePath ?? this.undoRestorePath,
        printNote: printNote ?? this.printNote,
        printCopies: printCopies ?? this.printCopies,
        themeMode: themeMode ?? this.themeMode,
        workEntryMode: workEntryMode ?? this.workEntryMode,
        dailyRequiredMinutes:
            dailyRequiredMinutes ?? this.dailyRequiredMinutes,
        monthlyRequiredMinutes:
            monthlyRequiredMinutes ?? this.monthlyRequiredMinutes,
        defaultBreakMinutes: defaultBreakMinutes ?? this.defaultBreakMinutes,
        overtimeBasis: overtimeBasis ?? this.overtimeBasis,
        overtimeMode: overtimeMode ?? this.overtimeMode,
        fixedOvertimeHourlyRate:
            fixedOvertimeHourlyRate ?? this.fixedOvertimeHourlyRate,
        isMarried: isMarried ?? this.isMarried,
        annualLeaveDays: annualLeaveDays ?? this.annualLeaveDays,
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
        'backup_warning': backupWarning,
        'safety_backup_path': safetyBackupPath,
        'undo_restore_path': undoRestorePath,
        'print_note': printNote,
        'print_copies': printCopies.toString(),
        'theme_mode': themeMode.name,
        'work_entry_mode': workEntryMode.name,
        'daily_required_minutes': dailyRequiredMinutes.toString(),
        'monthly_required_minutes': monthlyRequiredMinutes.toString(),
        'default_break_minutes': defaultBreakMinutes.toString(),
        'overtime_basis': overtimeBasis.name,
        'overtime_mode': overtimeMode.value,
        'fixed_overtime_hourly_rate': fixedOvertimeHourlyRate.toString(),
        'is_married': isMarried ? '1' : '0',
        'annual_leave_days': annualLeaveDays.toString(),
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
        backupWarning: map['backup_warning'] ?? '',
        safetyBackupPath: map['safety_backup_path'] ?? '',
        undoRestorePath: map['undo_restore_path'] ?? '',
        printNote: map['print_note'] ?? '',
        printCopies: int.tryParse(map['print_copies'] ?? '') ?? 1,
        themeMode: _parseThemeMode(map['theme_mode']),
        workEntryMode: _parseWorkEntryMode(map['work_entry_mode']),
        dailyRequiredMinutes: _parseInt(
          map['daily_required_minutes'],
          defaultDailyRequiredMinutes,
        ),
        monthlyRequiredMinutes: _parseInt(
          map['monthly_required_minutes'],
          defaultMonthlyRequiredMinutes,
        ),
        defaultBreakMinutes: _parseInt(map['default_break_minutes'], 0),
        overtimeBasis: _parseOvertimeBasis(map['overtime_basis']),
        overtimeMode: OvertimeMode.fromValue(map['overtime_mode']),
        fixedOvertimeHourlyRate:
            _parseInt(map['fixed_overtime_hourly_rate'], 0),
        isMarried: (map['is_married'] ?? '0') == '1',
        annualLeaveDays: _parseAnnualLeaveDays(map['annual_leave_days']),
      );

  static int _parseAnnualLeaveDays(String? value) {
    final int? parsed = int.tryParse(value ?? '');
    if (parsed == null || parsed <= 0 || parsed > maxAnnualLeaveDays) {
      return defaultAnnualLeaveDays;
    }
    return parsed;
  }

  static int _parseInt(String? value, int fallback) {
    final int? parsed = int.tryParse(value ?? '');
    return parsed == null || parsed < 0 ? fallback : parsed;
  }

  static AppThemeMode _parseThemeMode(String? value) {
    for (final AppThemeMode mode in AppThemeMode.values) {
      if (mode.name == value) return mode;
    }
    return AppThemeMode.system;
  }

  static WorkEntryMode _parseWorkEntryMode(String? value) {
    for (final WorkEntryMode mode in WorkEntryMode.values) {
      if (mode.name == value) return mode;
    }
    return WorkEntryMode.manual;
  }

  static OvertimeBasis _parseOvertimeBasis(String? value) {
    for (final OvertimeBasis basis in OvertimeBasis.values) {
      if (basis.name == value) return basis;
    }
    return OvertimeBasis.daily;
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
        'backupWarning': backupWarning,
        'safetyBackupPath': safetyBackupPath,
        'undoRestorePath': undoRestorePath,
        'printNote': printNote,
        'printCopies': printCopies,
        'themeMode': themeMode.name,
        'workEntryMode': workEntryMode.name,
        'dailyRequiredMinutes': dailyRequiredMinutes,
        'monthlyRequiredMinutes': monthlyRequiredMinutes,
        'defaultBreakMinutes': defaultBreakMinutes,
        'overtimeBasis': overtimeBasis.name,
        'overtimeMode': overtimeMode.value,
        'fixedOvertimeHourlyRate': fixedOvertimeHourlyRate,
        'isMarried': isMarried,
        'annualLeaveDays': annualLeaveDays,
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
        backupWarning: (json['backupWarning'] as String?) ?? '',
        safetyBackupPath: (json['safetyBackupPath'] as String?) ?? '',
        undoRestorePath: (json['undoRestorePath'] as String?) ?? '',
        printNote: (json['printNote'] as String?) ?? '',
        printCopies: (json['printCopies'] as num?)?.toInt() ?? 1,
        themeMode: _parseThemeMode(json['themeMode'] as String?),
        workEntryMode: _parseWorkEntryMode(json['workEntryMode'] as String?),
        dailyRequiredMinutes: (json['dailyRequiredMinutes'] as num?)?.toInt() ??
            defaultDailyRequiredMinutes,
        monthlyRequiredMinutes:
            (json['monthlyRequiredMinutes'] as num?)?.toInt() ??
                defaultMonthlyRequiredMinutes,
        defaultBreakMinutes: (json['defaultBreakMinutes'] as num?)?.toInt() ?? 0,
        overtimeBasis: _parseOvertimeBasis(json['overtimeBasis'] as String?),
        overtimeMode: OvertimeMode.fromValue(json['overtimeMode'] as String?),
        fixedOvertimeHourlyRate:
            (json['fixedOvertimeHourlyRate'] as num?)?.toInt() ?? 0,
        isMarried: (json['isMarried'] as bool?) ?? false,
        annualLeaveDays: _parseAnnualLeaveDays(
          (json['annualLeaveDays'] as num?)?.round().toString(),
        ),
      );

  String encode() => jsonEncode(toJson());

  factory AppSettings.decode(String source) =>
      AppSettings.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
