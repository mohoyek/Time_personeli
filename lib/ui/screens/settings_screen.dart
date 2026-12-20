import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/format.dart';
import '../../core/leave_balance.dart';
import '../../models/app_settings.dart';
import '../../providers/app_providers.dart';
import '../../services/attendance_service.dart';
import '../../services/backup_location.dart';
import '../../services/backup_service.dart';
import '../../services/file_share_service.dart';
import '../theme.dart';
import '../widgets/number_input_formatter.dart';
import '../widgets/page_body.dart';

/// Personal details, appearance, attendance settings and print options.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _job = TextEditingController();
  final TextEditingController _workplace = TextEditingController();
  final TextEditingController _personnel = TextEditingController();
  final TextEditingController _insurance = TextEditingController();
  final TextEditingController _printNote = TextEditingController();
  final TextEditingController _copies = TextEditingController(text: '1');
  final TextEditingController _annualLeave = TextEditingController();
  final TextEditingController _breakMinutes = TextEditingController();
  final TextEditingController _fixedOvertimeRate = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  AppThemeMode _themeMode = AppThemeMode.system;
  WorkEntryMode _entryMode = WorkEntryMode.manual;
  OvertimeBasis _overtimeBasis = OvertimeBasis.daily;
  OvertimeMode _overtimeMode = OvertimeMode.law;
  bool _isMarried = false;
  String _backupPath = '';
  bool _backupIsAndroid = false;
  bool _hasCustomBackupFolder = false;
  String _backupWarning = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final AppSettings settings =
        await ref.read(repositoryProvider).loadSettings();
    BackupFolderResolution? backup;
    bool isAndroid = false;
    try {
      final BackupService backupService = ref.read(backupServiceProvider);
      isAndroid = backupService.isAndroid;
      backup = await backupService.resolveBackupFolder(settings);
    } catch (_) {
      // Platform folders may be unavailable (for example in a widget test).
      backup = null;
    }
    if (!mounted) return;
    setState(() {
      _backupPath = backup?.folder ?? settings.backupFolder.trim();
      _backupIsAndroid = isAndroid;
      _hasCustomBackupFolder = settings.backupFolder.trim().isNotEmpty;
      _backupWarning = backup != null && backup.usedFallback
          ? (backup.warning ?? '')
          : settings.backupWarning;
      _name.text = settings.fullName;
      _job.text = settings.jobTitle;
      _workplace.text = settings.workplace;
      _personnel.text = settings.personnelCode;
      _insurance.text = settings.insuranceNumber;
      _printNote.text = settings.printNote;
      _copies.text = formatNumber(settings.printCopies);
      _annualLeave.text = formatNumber(settings.annualLeaveDays);
      _breakMinutes.text = formatNumber(settings.defaultBreakMinutes);
      _fixedOvertimeRate.text =
          formatNumber(settings.fixedOvertimeHourlyRate);
      _themeMode = settings.themeMode;
      _entryMode = settings.workEntryMode;
      _overtimeBasis = settings.overtimeBasis;
      _overtimeMode = settings.overtimeMode;
      _isMarried = settings.isMarried;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _job.dispose();
    _workplace.dispose();
    _personnel.dispose();
    _insurance.dispose();
    _printNote.dispose();
    _copies.dispose();
    _annualLeave.dispose();
    _breakMinutes.dispose();
    _fixedOvertimeRate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String? annualLeaveError =
        annualLeaveDaysError(_annualLeave.text);
    if (annualLeaveError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(annualLeaveError)),
      );
      return;
    }
    setState(() => _saving = true);
    // Read the persisted row so backup paths and flags set on other screens
    // are preserved.
    final AppSettings current =
        await ref.read(repositoryProvider).loadSettings();
    await ref.read(settingsProvider.notifier).save(
          current.copyWith(
            fullName: _name.text.trim(),
            jobTitle: _job.text.trim(),
            workplace: _workplace.text.trim(),
            personnelCode: _personnel.text.trim(),
            insuranceNumber: _insurance.text.trim(),
            printNote: _printNote.text.trim(),
            printCopies: parseInteger(_copies.text).clamp(1, 9),
            themeMode: _themeMode,
            workEntryMode: _entryMode,
            annualLeaveDays: parseInteger(_annualLeave.text),
            defaultBreakMinutes:
                parseInteger(_breakMinutes.text).clamp(0, 1440),
            overtimeBasis: _overtimeBasis,
            overtimeMode: _overtimeMode,
            fixedOvertimeHourlyRate:
                parseInteger(_fixedOvertimeRate.text).clamp(0, 1000000000),
            isMarried: _isMarried,
          ),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تنظیمات ذخیره شد.')),
    );
  }

  Future<void> _copyBackupPath() async {
    if (_backupPath.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _backupPath));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('مسیر پشتیبان کپی شد.')),
    );
  }

  Future<void> _shareLastBackup() async {
    final AppSettings settings =
        await ref.read(repositoryProvider).loadSettings();
    final BackupFileInfo? latest =
        await ref.read(backupServiceProvider).latestBackup(settings);
    if (!mounted) return;
    if (latest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هنوز پشتیبانی ساخته نشده است.')),
      );
      return;
    }
    const FileShareService share = FileShareService();
    final bool ok =
        await share.shareFile(latest.path, subject: 'پشتیبان ${AppInfo.appName}');
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اشتراک‌گذاری پشتیبان ناموفق بود.')),
      );
    }
  }

  Future<void> _resetBackupPath() async {
    final AppSettings current =
        await ref.read(repositoryProvider).loadSettings();
    final AppSettings next =
        current.copyWith(backupFolder: '', backupWarning: '');
    await ref.read(settingsProvider.notifier).save(next);
    if (!mounted) return;
    BackupFolderResolution? backup;
    bool isAndroid = false;
    try {
      final BackupService backupService = ref.read(backupServiceProvider);
      isAndroid = backupService.isAndroid;
      backup = await backupService.resolveBackupFolder(next);
    } catch (_) {
      backup = null;
    }
    if (!mounted) return;
    setState(() {
      _backupPath = backup?.folder ?? '';
      _backupIsAndroid = isAndroid;
      _hasCustomBackupFolder = false;
      _backupWarning =
          backup != null && backup.usedFallback ? (backup.warning ?? '') : '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('مسیر پیش‌فرض پشتیبان بازگردانده شد.')),
    );
  }

  /// The theme is applied at once, without pressing the save button.
  Future<void> _applyTheme(AppThemeMode mode) async {
    setState(() => _themeMode = mode);
    final AppSettings current =
        await ref.read(repositoryProvider).loadSettings();
    await ref
        .read(settingsProvider.notifier)
        .save(current.copyWith(themeMode: mode));
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات')),
      body: PageBody(
        maxWidth: 700,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: <Widget>[
                  const _SectionTitle('اطلاعات شخصی'),
                  const SizedBox(height: 8),
                  _field(_name, 'نام و نام خانوادگی'),
                  const SizedBox(height: 10),
                  _field(_job, 'عنوان شغلی'),
                  const SizedBox(height: 10),
                  _field(_workplace, 'محل کار'),
                  const SizedBox(height: 10),
                  _field(_personnel, 'کد پرسنلی (اختیاری)'),
                  const SizedBox(height: 10),
                  _field(_insurance, 'شماره بیمه (اختیاری)'),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    value: _isMarried,
                    onChanged: (bool value) =>
                        setState(() => _isMarried = value),
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'متأهل',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    subtitle: const Text(
                      'حق تاهل ثبت‌شده در قوانین به حقوق اضافه می‌شود.',
                      style: TextStyle(fontSize: 10.5),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _SectionTitle('ظاهر برنامه'),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<AppThemeMode>(
                              showSelectedIcon: false,
                              segments: const <ButtonSegment<AppThemeMode>>[
                                ButtonSegment<AppThemeMode>(
                                  value: AppThemeMode.system,
                                  label: Text('سیستم'),
                                  icon: Icon(Icons.brightness_auto, size: 16),
                                ),
                                ButtonSegment<AppThemeMode>(
                                  value: AppThemeMode.light,
                                  label: Text('روشن'),
                                  icon: Icon(Icons.light_mode_outlined,
                                      size: 16),
                                ),
                                ButtonSegment<AppThemeMode>(
                                  value: AppThemeMode.dark,
                                  label: Text('تیره'),
                                  icon: Icon(Icons.dark_mode_outlined,
                                      size: 16),
                                ),
                              ],
                              selected: <AppThemeMode>{_themeMode},
                              onSelectionChanged: (Set<AppThemeMode> value) =>
                                  _applyTheme(value.first),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '«سیستم» ظاهر برنامه را از دستگاه می‌گیرد. '
                            'این تنظیم بلافاصله اعمال می‌شود.',
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.7,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('تنظیمات حضور و اضافه‌کاری'),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const Text(
                            'نوع ثبت کارکرد',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<WorkEntryMode>(
                            showSelectedIcon: false,
                            segments: const <ButtonSegment<WorkEntryMode>>[
                              ButtonSegment<WorkEntryMode>(
                                value: WorkEntryMode.manual,
                                label: Text('دستی'),
                              ),
                              ButtonSegment<WorkEntryMode>(
                                value: WorkEntryMode.attendance,
                                label: Text('شناور'),
                              ),
                            ],
                            selected: <WorkEntryMode>{_entryMode},
                            onSelectionChanged: (Set<WorkEntryMode> value) =>
                                setState(() => _entryMode = value.first),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _entryMode == WorkEntryMode.attendance
                                ? 'شناور: ساعت ورود و خروج و مدت استراحت ثبت می‌شود. '
                                    'روزهای قدیمی که ساعت ندارند، دستی می‌مانند.'
                                : 'ساعت کارکرد و اضافه‌کاری را خودتان وارد می‌کنید.',
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.7,
                              color: palette.textMuted,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'مبنای اضافه‌کاری',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<OvertimeBasis>(
                            showSelectedIcon: false,
                            segments: const <ButtonSegment<OvertimeBasis>>[
                              ButtonSegment<OvertimeBasis>(
                                value: OvertimeBasis.daily,
                                label: Text('روزانه'),
                              ),
                              ButtonSegment<OvertimeBasis>(
                                value: OvertimeBasis.monthly,
                                label: Text('ماهانه'),
                              ),
                            ],
                            selected: <OvertimeBasis>{_overtimeBasis},
                            onSelectionChanged: (Set<OvertimeBasis> value) =>
                                setState(() => _overtimeBasis = value.first),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'روزانه: هر روز، ساعت‌های بیش از موظفی روز. '
                            'ماهانه: جمع ساعت‌های ماه منهای موظفی ماه.',
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.7,
                              color: palette.textMuted,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _annualLeave,
                            keyboardType: TextInputType.number,
                            inputFormatters: const <TextInputFormatter>[
                              ThousandsInputFormatter(),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'سهمیه مرخصی سالانه (روز)',
                              hintText: 'پیش‌فرض ۲۶ روز',
                              suffixText: 'روز',
                              helperText:
                                  'برای محاسبه مانده مرخصی در گزارش مرخصی',
                            ),
                          ),
                          const SizedBox(height: 10),
                          _minutesField(
                            _breakMinutes,
                            'استراحت پیش‌فرض هر روز (دقیقه)',
                            hint: 'اگر برای یک روز چیز دیگری وارد نشود',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('نحوه محاسبه اضافه‌کاری'),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          RadioGroup<OvertimeMode>(
                            groupValue: _overtimeMode,
                            onChanged: (OvertimeMode? value) {
                              if (value == null) return;
                              setState(() => _overtimeMode = value);
                            },
                            child: const Column(
                              children: <Widget>[
                                RadioListTile<OvertimeMode>(
                                  value: OvertimeMode.law,
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text('قانون کار',
                                      style: TextStyle(fontSize: 12.5)),
                                  subtitle: Text(
                                    'ساعت اضافه‌کاری × نرخ ساعتی × ضریب قوانین',
                                    style: TextStyle(fontSize: 10.5),
                                  ),
                                ),
                                RadioListTile<OvertimeMode>(
                                  value: OvertimeMode.fixedHourly,
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text('ثابت ساعتی',
                                      style: TextStyle(fontSize: 12.5)),
                                  subtitle: Text(
                                    'ساعت اضافه‌کاری × نرخ ثابت هر ساعت',
                                    style: TextStyle(fontSize: 10.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_overtimeMode == OvertimeMode.fixedHourly) ...<Widget>[
                            const SizedBox(height: 8),
                            TextField(
                              controller: _fixedOvertimeRate,
                              keyboardType: TextInputType.number,
                              inputFormatters: const <TextInputFormatter>[
                                ThousandsInputFormatter(),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'نرخ ثابت هر ساعت اضافه‌کاری',
                                suffixText: 'ریال',
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            'این انتخاب با ذخیره ماه در محاسبه ثبت می‌شود؛ '
                            'ماه‌های ذخیره‌شده قبلی عوض نمی‌شوند.',
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.7,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('پشتیبان‌گیری'),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const Text(
                            'مسیر ذخیره پشتیبان',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _backupPath.isEmpty ? 'در حال آماده‌سازی...' : _backupPath,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.5,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              OutlinedButton.icon(
                                onPressed: _backupPath.isEmpty
                                    ? null
                                    : _copyBackupPath,
                                icon: const Icon(Icons.copy_all_outlined,
                                    size: 16),
                                label: const Text('کپی مسیر'),
                              ),
                              if (_backupIsAndroid)
                                OutlinedButton.icon(
                                  onPressed: _shareLastBackup,
                                  icon: const Icon(Icons.share_outlined,
                                      size: 16),
                                  label: const Text(
                                      'اشتراک‌گذاری آخرین بکاپ'),
                                ),
                              if (_hasCustomBackupFolder)
                                TextButton(
                                  onPressed: _resetBackupPath,
                                  child: const Text(
                                      'بازگرداندن به مسیر پیش‌فرض'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _backupIsAndroid
                                ? 'در اندروید پشتیبان‌ها در پوشه مخصوص برنامه '
                                    'ذخیره می‌شوند و به دسترسی حافظه نیازی نیست. '
                                    'برای نگهداری یا انتقال، از «اشتراک‌گذاری '
                                    'آخرین بکاپ» استفاده کنید. انتخاب ریشه حافظه '
                                    'یا پوشه‌های محافظت‌شده ممکن نیست.'
                                : 'پوشه پشتیبان را از صفحه «پشتیبان‌گیری و بازیابی» '
                                    'می‌توانید تغییر دهید.',
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.7,
                              color: palette.textMuted,
                            ),
                          ),
                          if (_backupWarning.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 8),
                            Text(
                              _backupWarning,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.6,
                                color: palette.noticeText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('چاپ'),
                  const SizedBox(height: 8),
                  _field(_printNote, 'یادداشت پایین برگه چاپ'),
                  const SizedBox(height: 10),
                  _field(_copies, 'تعداد نسخه چاپ',
                      keyboardType: TextInputType.number, grouped: true),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'در حال ذخیره...' : 'ذخیره تنظیمات'),
                  ),
                  const SizedBox(height: 22),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'درباره برنامه',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${AppInfo.appName} • نسخه ${toPersianDigits(AppInfo.version)}\n'
                            'کاملاً آفلاین. همه داده‌ها در یک فایل SQLite روی همین دستگاه ذخیره می‌شوند.',
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.8,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool grouped = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: grouped
          ? const <TextInputFormatter>[ThousandsInputFormatter()]
          : null,
      decoration: InputDecoration(labelText: label),
    );
  }

  Widget _minutesField(
    TextEditingController controller,
    String label, {
    String? hint,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: const <TextInputFormatter>[ThousandsInputFormatter()],
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: controller.text.isEmpty
            ? null
            : formatMinutes(parseInteger(controller.text)),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );
  }
}
