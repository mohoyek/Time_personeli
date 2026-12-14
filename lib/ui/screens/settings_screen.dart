import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/format.dart';
import '../../models/app_settings.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import '../widgets/number_input_formatter.dart';
import '../widgets/page_body.dart';

/// Personal details used in the PDF header and (phase 2) the payslip.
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

  bool _loading = true;
  bool _saving = false;
  AppThemeMode _themeMode = AppThemeMode.system;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final AppSettings settings =
        await ref.read(repositoryProvider).loadSettings();
    if (!mounted) return;
    setState(() {
      _name.text = settings.fullName;
      _job.text = settings.jobTitle;
      _workplace.text = settings.workplace;
      _personnel.text = settings.personnelCode;
      _insurance.text = settings.insuranceNumber;
      _printNote.text = settings.printNote;
      _copies.text = settings.printCopies.toString();
      _themeMode = settings.themeMode;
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
    super.dispose();
  }

  Future<void> _save() async {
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
          ),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تنظیمات ذخیره شد.')),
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
                  const Text(
                    'اطلاعات شخصی',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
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
                  const SizedBox(height: 20),
                  const Text(
                    'ظاهر برنامه',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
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
                  const Text(
                    'چاپ',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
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
}
