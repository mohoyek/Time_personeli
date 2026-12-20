import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/app_settings.dart';

/// Platform families that need different backup destinations.
enum BackupPlatform { android, windows, other }

/// Result of resolving the folder used for backups.
class BackupFolderResolution {
  const BackupFolderResolution({
    required this.folder,
    this.usedFallback = false,
    this.warning,
  });

  final String folder;
  final bool usedFallback;
  final String? warning;
}

/// Chooses a writable backup folder per platform.
///
/// Android 11+ blocks raw access to the storage root and protected top-level
/// folders. The app therefore uses its own external files directory
/// (`Android/data/<package>/files/backups`), which needs no permission, stays
/// stable across restarts and is visible through a file manager or USB.
///
/// Windows and other desktop platforms keep the user-selected folder. A small
/// write/delete probe decides whether a saved folder is still usable; when it
/// is not, the service falls back to the app documents folder and returns a
/// Persian warning.
class BackupLocationService {
  BackupLocationService({
    BackupPlatform? platform,
    Future<Directory?> Function()? externalStorageDirectory,
    Future<Directory> Function()? documentsDirectory,
  })  : _platform = platform ?? _detectPlatform(),
        _externalStorageDirectory =
            externalStorageDirectory ?? getExternalStorageDirectory,
        _documentsDirectory =
            documentsDirectory ?? getApplicationDocumentsDirectory;

  final BackupPlatform _platform;
  final Future<Directory?> Function() _externalStorageDirectory;
  final Future<Directory> Function() _documentsDirectory;

  static const String androidFolderName = 'backups';
  static const String desktopFolderName = 'TimePersoneliBackups';

  BackupPlatform get platform => _platform;

  bool get isAndroid => _platform == BackupPlatform.android;

  static BackupPlatform _detectPlatform() {
    if (Platform.isAndroid) return BackupPlatform.android;
    if (Platform.isWindows) return BackupPlatform.windows;
    return BackupPlatform.other;
  }

  /// Default destination of this platform. The directory is created on demand.
  Future<Directory> defaultBackupDirectory() async {
    if (isAndroid) {
      final Directory? external = await _externalStorageDirectory();
      if (external != null) {
        return _ensureDirectory(
          Directory(p.join(external.path, androidFolderName)),
        );
      }
    }
    final Directory documents = await _documentsDirectory();
    return _ensureDirectory(
      Directory(p.join(documents.path, desktopFolderName)),
    );
  }

  /// Picks the folder for [settings] and reports whether a fallback was used.
  Future<BackupFolderResolution> resolve(AppSettings settings) async {
    final Directory defaultDir = await defaultBackupDirectory();
    final String custom = settings.backupFolder.trim();

    if (isAndroid) {
      // Only the app-specific external directory is reliable on Android.
      // A legacy raw path saved by an older version is ignored and reported.
      if (custom.isNotEmpty && custom != defaultDir.path) {
        return BackupFolderResolution(
          folder: defaultDir.path,
          usedFallback: true,
          warning: 'مسیر پشتیبان قبلی در اندروید قابل استفاده نیست؛ '
              'پشتیبان‌ها در مسیر پیش‌فرض برنامه ذخیره می‌شوند.',
        );
      }
      return BackupFolderResolution(folder: defaultDir.path);
    }

    if (custom.isEmpty) return BackupFolderResolution(folder: defaultDir.path);

    final String? error = await validateFolder(custom);
    if (error == null) return BackupFolderResolution(folder: custom);

    return BackupFolderResolution(
      folder: defaultDir.path,
      usedFallback: true,
      warning: 'پوشه انتخاب‌شده قابل نوشتن نیست؛ '
          'پشتیبان در مسیر پیش‌فرض ذخیره شد.',
    );
  }

  /// Checks that [folder] can be created and written. Returns a Persian error
  /// or null when the write/delete probe succeeds.
  Future<String?> validateFolder(String folder) async {
    final String trimmed = folder.trim();
    if (trimmed.isEmpty) return 'مسیر پوشه خالی است.';
    try {
      final Directory dir = Directory(trimmed);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final File probe = File(p.join(dir.path, '.write_test'));
      await probe.writeAsString('ok', flush: true);
      if (await probe.exists()) await probe.delete();
      return null;
    } catch (_) {
      return 'نوشتن در این پوشه ممکن نیست. پوشه دیگری انتخاب کنید.';
    }
  }

  Directory _ensureDirectory(Directory dir) {
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }
}
