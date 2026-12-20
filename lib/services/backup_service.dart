import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../core/app_info.dart';
import '../core/format.dart';
import '../data/repository.dart';
import '../models/app_settings.dart';
import 'backup_location.dart';

/// Metadata stored inside every backup zip.
class BackupManifest {
  const BackupManifest({
    required this.appVersion,
    required this.schemaVersion,
    required this.createdAt,
    required this.recordCounts,
  });

  final String appVersion;
  final int schemaVersion;
  final DateTime createdAt;
  final Map<String, int> recordCounts;

  int get totalRecords => recordCounts.values.fold(0, (int a, int b) => a + b);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'app': AppInfo.appNameEn,
        'appVersion': appVersion,
        'schemaVersion': schemaVersion,
        'createdAt': createdAt.toIso8601String(),
        'recordCounts': recordCounts,
      };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> raw = json['recordCounts'] is Map
        ? Map<String, dynamic>.from(json['recordCounts'] as Map)
        : <String, dynamic>{};
    return BackupManifest(
      appVersion: (json['appVersion'] as String?) ?? '?',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      recordCounts: raw.map<String, int>(
        (dynamic key, dynamic value) => MapEntry<String, int>(
          key.toString(),
          (value as num?)?.toInt() ?? 0,
        ),
      ),
    );
  }
}

class BackupResult {
  const BackupResult({required this.path, required this.manifest});

  final String path;
  final BackupManifest manifest;
}

class BackupFileInfo {
  const BackupFileInfo({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String path;
  final String fileName;
  final int sizeBytes;
  final DateTime modifiedAt;

  String get sizeLabel => '${formatNumber(sizeBytes / 1024, decimals: 0)} کیلوبایت';
  String get dateLabel => formatDateTime(modifiedAt);
}

class RestoreResult {
  const RestoreResult({
    required this.manifest,
    required this.safetyBackupPath,
    required this.newerSchema,
  });

  final BackupManifest manifest;

  /// Backup of the state before the restore, used by "undo last restore".
  final String safetyBackupPath;
  final bool newerSchema;
}

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Creates, restores and prunes the single-file zip backups.
///
/// A backup contains `database.db` and `manifest.json`. Restore always takes
/// a safety backup first, so one click can undo it.
class BackupService {
  BackupService(this.repository, {BackupLocationService? location})
      : location = location ?? BackupLocationService();

  final Repository repository;
  final BackupLocationService location;
  static const String _dbEntry = 'database.db';
  static const String _manifestEntry = 'manifest.json';

  bool get isAndroid => location.isAndroid;

  Future<Directory> defaultBackupDirectory() =>
      location.defaultBackupDirectory();

  /// Resolves the effective folder and reports a fallback warning when the
  /// configured folder is not usable on this platform.
  Future<BackupFolderResolution> resolveBackupFolder(
    AppSettings settings,
  ) =>
      location.resolve(settings);

  /// Folder that is used when the user did not choose one for auto backups.
  Future<String> autoBackupFolder(AppSettings settings) async =>
      (await resolveBackupFolder(settings)).folder;

  /// Newest backup in the resolved folder, or null when there is none.
  Future<BackupFileInfo?> latestBackup(AppSettings settings) async {
    final String folder = await autoBackupFolder(settings);
    final List<BackupFileInfo> items = await listBackups(folder);
    return items.isEmpty ? null : items.first;
  }

  Future<BackupResult> createBackup({String? folder, String? note}) async {
    await repository.checkpoint();
    final File databaseFile = File(repository.databasePath);
    if (!databaseFile.existsSync()) {
      throw BackupException('فایل پایگاه داده پیدا نشد.');
    }

    final Map<String, int> counts = await repository.recordCounts();
    final BackupManifest manifest = BackupManifest(
      appVersion: AppInfo.version,
      schemaVersion: AppInfo.schemaVersion,
      createdAt: DateTime.now(),
      recordCounts: counts,
    );

    final Archive archive = Archive();
    final List<int> dbBytes = await databaseFile.readAsBytes();
    archive.addFile(ArchiveFile(_dbEntry, dbBytes.length, dbBytes));
    final List<int> manifestBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
    );
    archive.addFile(
      ArchiveFile(_manifestEntry, manifestBytes.length, manifestBytes),
    );

    final List<int>? encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw BackupException('ساخت فایل فشرده ناموفق بود.');

    final String targetFolder =
        folder ?? (await defaultBackupDirectory()).path;
    final Directory dir = Directory(targetFolder);
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final String stamp = _fileStamp(DateTime.now());
    final String safeNote = (note ?? '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')
        .trim();
    final String fileName = '${AppInfo.backupPrefix}$stamp'
        '${safeNote.isEmpty ? '' : '_$safeNote'}.zip';
    final File target = File(p.join(dir.path, fileName));
    await target.writeAsBytes(encoded, flush: true);

    return BackupResult(path: target.path, manifest: manifest);
  }

  Future<List<BackupFileInfo>> listBackups(String folder) async {
    final Directory dir = Directory(folder);
    if (!dir.existsSync()) return const <BackupFileInfo>[];
    final List<FileSystemEntity> entries = dir.listSync();
    final List<BackupFileInfo> items = <BackupFileInfo>[];
    for (final FileSystemEntity entity in entries) {
      if (entity is! File) continue;
      final String name = p.basename(entity.path);
      if (!name.startsWith(AppInfo.backupPrefix) || !name.endsWith('.zip')) {
        continue;
      }
      final FileStat stat = entity.statSync();
      items.add(
        BackupFileInfo(
          path: entity.path,
          fileName: name,
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
        ),
      );
    }
    items.sort((BackupFileInfo a, BackupFileInfo b) =>
        b.modifiedAt.compareTo(a.modifiedAt));
    return items;
  }

  /// Keeps the newest [AppInfo.keepAutoBackups] files in [folder].
  Future<int> pruneBackups(String folder) async {
    final List<BackupFileInfo> items = await listBackups(folder);
    if (items.length <= AppInfo.keepAutoBackups) return 0;
    int removed = 0;
    for (final BackupFileInfo item in items.skip(AppInfo.keepAutoBackups)) {
      try {
        File(item.path).deleteSync();
        removed += 1;
      } catch (_) {
        // A locked file is skipped; it will be pruned on the next run.
      }
    }
    return removed;
  }

  /// Creates today's auto backup if it is missing. Returns the new file path.
  Future<String?> runAutoBackupIfNeeded() async {
    final AppSettings settings = await repository.loadSettings();
    if (!settings.autoBackupEnabled) return null;
    final String today = dateKey(DateTime.now());
    if (settings.lastAutoBackupDate == today) return null;

    final BackupFolderResolution resolution =
        await resolveBackupFolder(settings);
    String folder = resolution.folder;
    String warning = resolution.usedFallback ? (resolution.warning ?? '') : '';
    BackupResult result;
    try {
      result = await createBackup(folder: folder);
    } catch (_) {
      // The folder may have become unwritable after the probe. Fall back once
      // to the app-specific/documents default and report it.
      final String fallbackFolder = (await defaultBackupDirectory()).path;
      if (fallbackFolder == folder) rethrow;
      folder = fallbackFolder;
      warning = 'پوشه پشتیبان قابل نوشتن نبود؛ '
          'پشتیبان در مسیر پیش‌فرض برنامه ذخیره شد.';
      result = await createBackup(folder: folder);
    }
    await pruneBackups(folder);
    await repository.saveSettings(
      settings.copyWith(
        lastAutoBackupDate: today,
        backupWarning: warning,
      ),
    );
    return result.path;
  }

  /// Reads only the manifest, for a fast version/record check.
  Future<BackupManifest> readManifest(File zipFile) async {
    final Archive archive = _decode(await zipFile.readAsBytes());
    final ArchiveFile? manifestFile = _find(archive, _manifestEntry);
    if (manifestFile == null) {
      throw BackupException('این فایل پشتیبان معتبر نیست (manifest ندارد).');
    }
    final Map<String, dynamic> json =
        jsonDecode(utf8.decode(_bytes(manifestFile))) as Map<String, dynamic>;
    return BackupManifest.fromJson(json);
  }

  /// Replaces the live database with [zipFile].
  ///
  /// The caller must confirm with the user before calling this. A safety
  /// backup of the current state is always written first.
  Future<RestoreResult> restoreFromArchive(
    File zipFile, {
    bool allowNewerSchema = false,
  }) async {
    if (!zipFile.existsSync()) {
      throw BackupException('فایل پشتیبان پیدا نشد.');
    }
    final Archive archive = _decode(await zipFile.readAsBytes());
    final ArchiveFile? manifestFile = _find(archive, _manifestEntry);
    final ArchiveFile? dbFile = _find(archive, _dbEntry);
    if (manifestFile == null || dbFile == null) {
      throw BackupException('ساختار فایل پشتیبان ناقص است.');
    }
    final BackupManifest manifest = BackupManifest.fromJson(
      jsonDecode(utf8.decode(_bytes(manifestFile))) as Map<String, dynamic>,
    );
    if (manifest.schemaVersion > AppInfo.schemaVersion && !allowNewerSchema) {
      throw BackupException(
        'ساختار این پشتیبان از نسخه برنامه جدیدتر است '
        '(نسخه ${manifest.schemaVersion} در مقابل ${AppInfo.schemaVersion}).',
      );
    }

    // 1) Safety backup of the current state.
    final BackupResult safety = await createBackup(
      folder: (await defaultBackupDirectory()).path,
      note: 'safety',
    );

    // 2) Replace the database file while it is closed.
    final List<int> incoming = _bytes(dbFile);
    await repository.closeDatabase();
    final File target = File(repository.databasePath);
    final Directory parent = target.parent;
    if (!parent.existsSync()) parent.createSync(recursive: true);
    await target.writeAsBytes(incoming, flush: true);
    // 3) An older backup carries an older schema version. Reopening the file
    // runs the same `onUpgrade` migrations as a normal app start, so a backup
    // from a previous app version is migrated in place instead of being
    // rejected. A newer backup only reaches this point after the user
    // confirmed the warning, and its extra tables stay untouched.
    for (final String suffix in <String>['-journal', '-wal', '-shm']) {
      final File side = File('${target.path}$suffix');
      if (side.existsSync()) {
        try {
          side.deleteSync();
        } catch (_) {
          // Ignore a lock on a stale journal file.
        }
      }
    }
    await repository.appDatabase.reopen();

    // 4) Remember the safety backup for "undo last restore".
    final AppSettings settings = await repository.loadSettings();
    await repository.saveSettings(
      settings.copyWith(
        safetyBackupPath: safety.path,
        undoRestorePath: safety.path,
      ),
    );

    return RestoreResult(
      manifest: manifest,
      safetyBackupPath: safety.path,
      newerSchema: manifest.schemaVersion > AppInfo.schemaVersion,
    );
  }

  /// Restores the backup that was taken right before the last restore.
  Future<RestoreResult> undoLastRestore() async {
    final AppSettings settings = await repository.loadSettings();
    final String path = settings.undoRestorePath.trim();
    if (path.isEmpty) {
      throw BackupException('پشتیبان قبلی برای بازگردانی وجود ندارد.');
    }
    final File file = File(path);
    if (!file.existsSync()) {
      throw BackupException('فایل پشتیبان قبلی پیدا نشد.');
    }
    final RestoreResult result =
        await restoreFromArchive(file, allowNewerSchema: true);
    final AppSettings updated = await repository.loadSettings();
    await repository.saveSettings(updated.copyWith(undoRestorePath: ''));
    return result;
  }

  Archive _decode(List<int> bytes) {
    try {
      return ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw BackupException('فایل زیپ قابل خواندن نیست.');
    }
  }

  ArchiveFile? _find(Archive archive, String name) {
    for (final ArchiveFile file in archive.files) {
      if (file.name == name) return file;
    }
    return null;
  }

  Uint8List _bytes(ArchiveFile file) {
    final dynamic content = file.content;
    if (content is Uint8List) return content;
    if (content is List<int>) return Uint8List.fromList(content);
    return Uint8List(0);
  }

  String _fileStamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}_'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }
}
