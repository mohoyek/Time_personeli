import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/format.dart';
import '../../models/app_settings.dart';
import '../../providers/app_providers.dart';
import '../../services/backup_location.dart';
import '../../services/backup_service.dart';
import '../../services/file_share_service.dart';
import '../theme.dart';
import '../widgets/page_body.dart';

/// Resolved folder and fallback warning.
final backupResolutionProvider =
    FutureProvider.autoDispose<BackupFolderResolution>((Ref ref) async {
  final AppSettings settings = ref.watch(settingsProvider);
  return ref.watch(backupServiceProvider).resolveBackupFolder(settings);
});

/// Folder used for auto and manual backups.
final backupFolderProvider = FutureProvider.autoDispose<String>((Ref ref) async {
  final BackupFolderResolution resolution =
      await ref.watch(backupResolutionProvider.future);
  return resolution.folder;
});

/// Backup zip files in that folder, newest first.
final backupFilesProvider =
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
    final AppPalette palette = context.palette;
    final AppSettings settings = ref.watch(settingsProvider);
    final AsyncValue<List<BackupFileInfo>> filesAsync =
        ref.watch(backupFilesProvider);
    final BackupService backupService = ref.watch(backupServiceProvider);
    final bool isAndroid = backupService.isAndroid;
    final BackupFolderResolution? resolution =
        ref.watch(backupResolutionProvider).asData?.value;
    final String resolvedFolder =
        resolution?.folder ?? settings.backupFolder;
    final String warning = settings.backupWarning.isNotEmpty
        ? settings.backupWarning
        : (resolution?.warning ?? '');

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
                      resolvedFolder.isEmpty
                          ? (isAndroid
                              ? 'پوشه مخصوص برنامه'
                              : 'پوشه پیش‌فرض اسناد برنامه')
                          : resolvedFolder,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.textMuted,
                      ),
                    ),
                    trailing: isAndroid
                        ? (settings.backupFolder.trim().isEmpty
                            ? null
                            : TextButton(
                                onPressed: _busy ? null : _resetFolder,
                                child: const Text('مسیر پیش‌فرض'),
                              ))
                        : TextButton(
                            onPressed: _busy ? null : _pickFolder,
                            child: const Text('تغییر'),
                          ),
                  ),
                  if (isAndroid)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text(
                        'در اندروید پشتیبان‌ها در پوشه مخصوص برنامه ذخیره '
                        'می‌شوند؛ انتخاب ریشه حافظه یا پوشه‌های محافظت‌شده '
                        'ممکن نیست. برای نگهداری یا انتقال، از اشتراک‌گذاری '
                        'بکاپ استفاده کنید.',
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.7,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (warning.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.noticeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  warning,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.6,
                    color: palette.noticeText,
                  ),
                ),
              ),
            ],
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
                          leading: Icon(Icons.archive_outlined,
                              size: 20, color: palette.primary),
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
                              color: palette.textMuted,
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
                        color: palette.textMuted,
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
              style: TextStyle(fontSize: 10.5, color: palette.textMuted),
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
    final BackupService service = ref.read(backupServiceProvider);
    if (service.isAndroid) {
      final bool? proceed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('انتخاب پوشه پشتیبان'),
          content: const Text(
            'در اندروید باید یک زیرپوشه انتخاب کنید (مثلاً داخل '
            'Documents یا پوشه جدید). انتخاب ریشه حافظه یا پوشه‌های '
            'محافظت‌شده ممکن نیست.',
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
    final String? path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'پوشه پشتیبان را انتخاب کنید',
    );
    if (path == null || path.trim().isEmpty || !mounted) return;
    final String? error = await service.location.validateFolder(path);
    if (!mounted) return;
    if (error != null) {
      _message(error);
      return;
    }
    final AppSettings settings = ref.read(settingsProvider);
    await ref.read(settingsProvider.notifier).save(
          settings.copyWith(backupFolder: path, backupWarning: ''),
        );
    if (!mounted) return;
    ref.invalidate(backupResolutionProvider);
    ref.invalidate(backupFolderProvider);
    ref.invalidate(backupFilesProvider);
  }

  Future<void> _resetFolder() async {
    final AppSettings settings = ref.read(settingsProvider);
    await ref.read(settingsProvider.notifier).save(
          settings.copyWith(backupFolder: '', backupWarning: ''),
        );
    if (!mounted) return;
    ref.invalidate(backupResolutionProvider);
    ref.invalidate(backupFolderProvider);
    ref.invalidate(backupFilesProvider);
    _message('مسیر پیش‌فرض پشتیبان بازگردانده شد.');
  }

  Future<void> _createBackup() async {
    final AppSettings settings = ref.read(settingsProvider);
    final BackupService service = ref.read(backupServiceProvider);
    setState(() => _busy = true);
    try {
      final BackupFolderResolution resolution =
          await service.resolveBackupFolder(settings);
      final BackupResult result =
          await service.createBackup(folder: resolution.folder);
      if (resolution.usedFallback && resolution.warning != null) {
        await ref.read(settingsProvider.notifier).save(
              settings.copyWith(backupWarning: resolution.warning),
            );
      } else if (settings.backupWarning.isNotEmpty) {
        await ref.read(settingsProvider.notifier).save(
              settings.copyWith(backupWarning: ''),
            );
      }
      if (!mounted) return;
      ref.invalidate(backupResolutionProvider);
      ref.invalidate(backupFilesProvider);
      final String prefix = resolution.usedFallback && resolution.warning != null
          ? '${resolution.warning} '
          : '';
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '$prefixپشتیبان ساخته شد '
            '(${toPersianDigits(result.manifest.totalRecords)} رکورد): '
            '${result.path}',
          ),
          action: SnackBarAction(
            label: 'اشتراک‌گذاری',
            onPressed: () => _shareFile(result.path),
          ),
        ),
      );
    } catch (error) {
      _message('پشتیبان‌گیری ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareFile(String path) async {
    const FileShareService share = FileShareService();
    final bool ok =
        await share.shareFile(path, subject: 'پشتیبان ${AppInfo.appName}');
    if (!ok && mounted) {
      _message('اشتراک‌گذاری پشتیبان ناموفق بود.');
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
