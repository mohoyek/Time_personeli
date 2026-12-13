import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/format.dart';
import '../../models/app_settings.dart';
import '../../providers/app_providers.dart';
import '../../services/backup_service.dart';
import '../theme.dart';
import '../widgets/page_body.dart';

/// Folder used for auto and manual backups.
final FutureProvider<String> backupFolderProvider =
    FutureProvider.autoDispose<String>((Ref ref) async {
  final AppSettings settings = ref.watch(settingsProvider);
  return ref.watch(backupServiceProvider).autoBackupFolder(settings);
});

/// Backup zip files in that folder, newest first.
final FutureProvider<List<BackupFileInfo>> backupFilesProvider =
    FutureProvider.autoDispose<List<BackupFileInfo>>((Ref ref) async {
  final String folder = await ref.watch(backupFolderProvider.future);
  return ref.watch(backupServiceProvider).listBackups(folder);
});

/// Manual backup, automatic daily backup and restore with rollback.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = ref.watch(settingsProvider);
    final AsyncValue<List<BackupFileInfo>> filesAsync =
        ref.watch(backupFilesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('پشتیبان‌گیری و بازیابی')),
      body: PageBody(
        maxWidth: 820,
        child: ListView(
          children: <Widget>[
            Card(
              child: Column(
                children: <Widget>[
                  SwitchListTile.adaptive(
                    value: settings.autoBackupEnabled,
                    onChanged: _busy ? null : _toggleAutoBackup,
                    title: const Text(
                      'پشتیبان خودکار روزانه',
                      style: TextStyle(fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'در اولین اجرای هر روز یک نسخه ساخته می‌شود؛ ۱۰ نسخه آخر نگه داشته می‌شود.',
                      style: TextStyle(fontSize: 10.5),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    title: const Text('پوشه پشتیبان',
                        style: TextStyle(fontSize: 13)),
                    subtitle: Text(
                      settings.backupFolder.isEmpty
                          ? 'پوشه پیش‌فرض اسناد برنامه'
                          : settings.backupFolder,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: _busy ? null : _pickFolder,
                      child: const Text('تغییر'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _createBackup,
              icon: const Icon(Icons.backup_outlined, size: 19),
              label: Text(_busy ? 'در حال انجام...' : 'پشتیبان‌گیری دستی'),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                const Text(
                  'نسخه‌های موجود',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'تازه‌سازی',
                  onPressed: () => ref.invalidate(backupFilesProvider),
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Card(
              child: filesAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (Object error, StackTrace stack) => Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text('خطا در خواندن پوشه: $error'),
                ),
                data: (List<BackupFileInfo> files) {
                  if (files.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'هنوز پشتیبانی ساخته نشده است.',
                        style: TextStyle(fontSize: 12),
                      ),
                    );
                  }
                  return Column(
                    children: <Widget>[
                      for (int i = 0; i < files.length; i++) ...<Widget>[
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.archive_outlined,
                              size: 20, color: AppColors.primary),
                          title: Text(
                            files[i].fileName,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            '${files[i].dateLabel} • ${files[i].sizeLabel}',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: _busy
                                ? null
                                : () => _restoreFromPath(files[i].path),
                            child: const Text('بازیابی'),
                          ),
                        ),
                        if (i != files.length - 1) const Divider(height: 1),
                      ],
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(Icons.restore_page_outlined),
                    title: const Text('بازیابی از فایل',
                        style: TextStyle(fontSize: 13)),
                    subtitle: const Text(
                      'قبل از بازیابی، به‌صورت خودکار یک پشتیبان ایمنی ساخته می‌شود.',
                      style: TextStyle(fontSize: 10.5),
                    ),
                    trailing: const Icon(Icons.chevron_left, size: 18),
                    onTap: _busy ? null : _pickAndRestore,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    enabled: !_busy && settings.undoRestorePath.isNotEmpty,
                    leading: const Icon(Icons.undo),
                    title: const Text('بازگرداندن آخرین بازیابی',
                        style: TextStyle(fontSize: 13)),
                    subtitle: Text(
                      settings.undoRestorePath.isEmpty
                          ? 'بازیابی‌ای انجام نشده است.'
                          : 'بازگشت به وضعیت قبل از آخرین بازیابی',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_left, size: 18),
                    onTap: _busy ? null : _undoRestore,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'پشتیبان یک فایل zip شامل پایگاه داده و اطلاعات نسخه است. '
              'فایل پایگاه داده اصلی در این صفحه نمایش داده نمی‌شود.',
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleAutoBackup(bool value) async {
    final AppSettings settings = ref.read(settingsProvider);
    await ref
        .read(settingsProvider.notifier)
        .save(settings.copyWith(autoBackupEnabled: value));
  }

  Future<void> _pickFolder() async {
    final String? path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'پوشه پشتیبان را انتخاب کنید',
    );
    if (path == null || !mounted) return;
    final AppSettings settings = ref.read(settingsProvider);
    await ref
        .read(settingsProvider.notifier)
        .save(settings.copyWith(backupFolder: path));
    if (!mounted) return;
    ref.invalidate(backupFolderProvider);
    ref.invalidate(backupFilesProvider);
  }

  Future<void> _createBackup() async {
    final AppSettings settings = ref.read(settingsProvider);
    final BackupService service = ref.read(backupServiceProvider);
    setState(() => _busy = true);
    try {
      final String folder = await service.autoBackupFolder(settings);
      final BackupResult result = await service.createBackup(folder: folder);
      if (!mounted) return;
      ref.invalidate(backupFilesProvider);
      _message('پشتیبان ساخته شد (${toPersianDigits(result.manifest.totalRecords)} رکورد).');
    } catch (error) {
      _message('پشتیبان‌گیری ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndRestore() async {
    final FilePickerResult? picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: <String>['zip'],
      dialogTitle: 'فایل پشتیبان را انتخاب کنید',
    );
    final String? path = picked?.files.single.path;
    if (path == null) return;
    await _restoreFromPath(path);
  }

  Future<void> _restoreFromPath(String path) async {
    final BackupService service = ref.read(backupServiceProvider);
    final File file = File(path);
    setState(() => _busy = true);
    try {
      final BackupManifest manifest = await service.readManifest(file);
      final bool newer = manifest.schemaVersion > AppInfo.schemaVersion;
      if (!mounted) return;

      if (newer) {
        final bool? proceed = await showDialog<bool>(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            title: const Text('نسخه جدیدتر است'),
            content: Text(
              'این پشتیبان با نسخه ${manifest.schemaVersion} ساخته شده و '
              'از نسخه فعلی برنامه جدیدتر است. بازیابی ممکن است مشکل ایجاد کند. '
              'ادامه می‌دهید؟',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('انصراف'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('ادامه'),
              ),
            ],
          ),
        );
        if (proceed != true) return;
      }

      final bool? confirm = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('بازیابی پایگاه داده'),
          content: Text(
            'تاریخ پشتیبان: ${formatDateTime(manifest.createdAt)}\n'
            'نسخه برنامه: ${manifest.appVersion}\n'
            'تعداد رکوردها: ${toPersianDigits(manifest.totalRecords)}\n\n'
            'داده‌های فعلی با این پشتیبان جایگزین می‌شوند. '
            'قبل از بازیابی یک پشتیبان ایمنی ساخته می‌شود.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('بازیابی'),
            ),
          ],
        ),
      );
      if (confirm != true) return;

      final RestoreResult result =
          await service.restoreFromArchive(file, allowNewerSchema: newer);
      refreshAllData(ref);
      await ref.read(settingsProvider.notifier).reload();
      if (!mounted) return;
      ref.invalidate(backupFilesProvider);
      _message(
        'بازیابی انجام شد (${toPersianDigits(result.manifest.totalRecords)} رکورد). '
        'در صورت نیاز از «بازگرداندن آخرین بازیابی» استفاده کنید.',
      );
    } catch (error) {
      _message('بازیابی ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undoRestore() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('بازگرداندن آخرین بازیابی'),
        content: const Text(
          'وضعیت قبل از آخرین بازیابی برگردانده می‌شود. ادامه می‌دهید؟',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('بازگرداندن'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).undoLastRestore();
      refreshAllData(ref);
      await ref.read(settingsProvider.notifier).reload();
      if (!mounted) return;
      ref.invalidate(backupFilesProvider);
      _message('وضعیت قبلی بازگردانده شد.');
    } catch (error) {
      _message('بازگردانی ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }
}
