import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_database.dart';
import '../core/month_navigation.dart';
import '../data/repository.dart';
import '../models/app_settings.dart';
import '../models/jalali_month.dart';
import '../models/law_version.dart';
import '../models/mission.dart';
import '../models/monthly_adjustment.dart';
import '../models/monthly_calc.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import '../services/backup_service.dart';
import '../services/excel_export_service.dart';
import '../services/law_version_service.dart';
import '../services/month_payroll_service.dart';
import '../services/pdf_report_service.dart';
import '../services/printing_service.dart';

/// Overridden in `main()` with the opened database.
final Provider<AppDatabase> appDatabaseProvider =
    Provider<AppDatabase>((Ref ref) {
  throw UnimplementedError('appDatabaseProvider must be overridden');
});

final Provider<Repository> repositoryProvider = Provider<Repository>(
  (Ref ref) => Repository(ref.watch(appDatabaseProvider)),
);

final Provider<BackupService> backupServiceProvider = Provider<BackupService>(
  (Ref ref) => BackupService(ref.watch(repositoryProvider)),
);

final Provider<LawVersionService> lawVersionServiceProvider =
    Provider<LawVersionService>(
  (Ref ref) => LawVersionService(ref.watch(repositoryProvider)),
);

final Provider<MonthPayrollService> monthPayrollServiceProvider =
    Provider<MonthPayrollService>(
  (Ref ref) => MonthPayrollService(ref.watch(repositoryProvider)),
);

final Provider<ExcelExportService> excelExportServiceProvider =
    Provider<ExcelExportService>((Ref ref) => const ExcelExportService());

final Provider<PdfReportService> pdfReportServiceProvider =
    Provider<PdfReportService>((Ref ref) => const PdfReportService());

final Provider<PrintingService> printingServiceProvider =
    Provider<PrintingService>((Ref ref) => const PrintingService());

/// Currently selected payroll month (shared by dashboard, work log, payroll
/// and reports).
final StateProvider<JalaliMonth> selectedMonthProvider =
    StateProvider<JalaliMonth>((Ref ref) => JalaliMonth.current());

/// Bumped by Ctrl+F so the work log expands and focuses its search field.
final StateProvider<int> searchFocusRequestProvider =
    StateProvider<int>((Ref ref) => 0);

/// Day highlighted by the arrow-key shortcuts in the work-log calendar.
final StateProvider<DateTime?> workLogSelectedDayProvider =
    StateProvider<DateTime?>((Ref ref) => null);

final StateNotifierProvider<SettingsController, AppSettings>
    settingsProvider =
    StateNotifierProvider<SettingsController, AppSettings>(
  (Ref ref) => SettingsController(ref),
);

class SettingsController extends StateNotifier<AppSettings> {
  SettingsController(this._ref) : super(const AppSettings()) {
    _load();
  }

  final Ref _ref;

  Future<void> _load() async {
    final AppSettings loaded =
        await _ref.read(repositoryProvider).loadSettings();
    if (!mounted) return;
    state = loaded;
    // Restore the last opened month on app start. Missing or invalid values
    // fall back to the current Jalali month.
    final JalaliMonth restored = monthFromSetting(
      loaded.lastOpenedYearMonth,
      fallback: JalaliMonth.current(),
    );
    _ref.read(selectedMonthProvider.notifier).state = restored;
  }

  Future<void> save(AppSettings next) async {
    await _ref.read(repositoryProvider).saveSettings(next);
    if (mounted) state = next;
  }

  Future<void> reload() async {
    final AppSettings loaded =
        await _ref.read(repositoryProvider).loadSettings();
    if (mounted) state = loaded;
  }
}

final FutureProvider<List<LawVersion>> lawVersionsProvider =
    FutureProvider<List<LawVersion>>(
  (Ref ref) => ref.watch(repositoryProvider).lawVersions(),
);

final FutureProvider<List<WorkDay>> workDaysProvider =
    FutureProvider<List<WorkDay>>((Ref ref) async {
  final JalaliMonth month = ref.watch(selectedMonthProvider);
  return ref
      .watch(repositoryProvider)
      .workDaysBetween(month.firstDay, month.lastDay);
});

final FutureProvider<List<Mission>> missionsProvider =
    FutureProvider<List<Mission>>(
  (Ref ref) => ref.watch(repositoryProvider).allMissions(),
);

final FutureProvider<List<Mission>> monthMissionsProvider =
    FutureProvider<List<Mission>>((Ref ref) async {
  final JalaliMonth month = ref.watch(selectedMonthProvider);
  return ref
      .watch(repositoryProvider)
      .missionsBetween(month.firstDay, month.lastDay);
});

/// Custom benefits and deductions of the selected month.
final FutureProvider<List<MonthlyAdjustment>> monthAdjustmentsProvider =
    FutureProvider<List<MonthlyAdjustment>>((Ref ref) {
  final JalaliMonth month = ref.watch(selectedMonthProvider);
  return ref.watch(repositoryProvider).monthlyAdjustments(month.key);
});

/// Saved snapshot of the selected month, if any.
final FutureProvider<MonthlyCalc?> monthCalcProvider =
    FutureProvider<MonthlyCalc?>((Ref ref) {
  final JalaliMonth month = ref.watch(selectedMonthProvider);
  return ref.watch(repositoryProvider).monthlyCalc(month.key);
});

/// Live (not saved) calculation for the selected month.
final FutureProvider<PayrollResult> liveResultProvider =
    FutureProvider<PayrollResult>((Ref ref) {
  final JalaliMonth month = ref.watch(selectedMonthProvider);
  return ref.watch(monthPayrollServiceProvider).calculate(month);
});

/// Month totals used by the work log header (live, not saved).
final FutureProvider<PayrollResult> monthTotalsProvider =
    FutureProvider<PayrollResult>((Ref ref) {
  final JalaliMonth month = ref.watch(selectedMonthProvider);
  return ref.watch(monthPayrollServiceProvider).calculate(month);
});

/// Changes the selected month and saves it in the existing settings table so
/// the work log reopens on the same month after a restart.
Future<void> selectMonth(WidgetRef ref, JalaliMonth month) async {
  ref.read(selectedMonthProvider.notifier).state = month;
  await ref
      .read(repositoryProvider)
      .saveSetting(lastOpenedMonthKey, month.key);
}

/// Invalidates everything that depends on the current month's data.
void refreshMonthData(WidgetRef ref) {
  ref.invalidate(workDaysProvider);
  ref.invalidate(monthAdjustmentsProvider);
  ref.invalidate(monthMissionsProvider);
  ref.invalidate(monthCalcProvider);
  ref.invalidate(liveResultProvider);
  ref.invalidate(monthTotalsProvider);
}

/// Invalidates all list providers (missions list, rules list).
void refreshAllData(WidgetRef ref) {
  refreshMonthData(ref);
  ref.invalidate(missionsProvider);
  ref.invalidate(lawVersionsProvider);
}
