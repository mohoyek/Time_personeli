import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/services/backup_location.dart';

/// Section 1: platform-aware backup folder selection and fallback.
void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_backup_');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  BackupLocationService service({
    required BackupPlatform platform,
    required Directory external,
    required Directory documents,
  }) =>
      BackupLocationService(
        platform: platform,
        externalStorageDirectory: () async => external,
        documentsDirectory: () async => documents,
      );

  test('Android default is the app-specific external backups folder',
      () async {
    final Directory external = Directory(p.join(tempDir.path, 'external'));
    final Directory documents = Directory(p.join(tempDir.path, 'documents'));
    final BackupLocationService location = service(
      platform: BackupPlatform.android,
      external: external,
      documents: documents,
    );

    final BackupFolderResolution resolution =
        await location.resolve(const AppSettings());

    expect(resolution.usedFallback, isFalse);
    expect(resolution.warning, isNull);
    expect(resolution.folder, p.join(external.path, 'backups'));
    expect(Directory(resolution.folder).existsSync(), isTrue);
  });

  test('Android ignores a legacy raw folder path and warns', () async {
    final Directory external = Directory(p.join(tempDir.path, 'external'));
    final Directory documents = Directory(p.join(tempDir.path, 'documents'));
    final BackupLocationService location = service(
      platform: BackupPlatform.android,
      external: external,
      documents: documents,
    );

    final BackupFolderResolution resolution = await location.resolve(
      const AppSettings(backupFolder: '/storage/emulated/0/Documents/backup'),
    );

    expect(resolution.usedFallback, isTrue);
    expect(resolution.warning, isNotNull);
    expect(resolution.warning, contains('اندروید'));
    expect(resolution.folder, p.join(external.path, 'backups'));
  });

  test('Windows keeps a writable custom folder', () async {
    final Directory external = Directory(p.join(tempDir.path, 'external'));
    final Directory documents = Directory(p.join(tempDir.path, 'documents'));
    final Directory custom = Directory(p.join(tempDir.path, 'custom'));
    final BackupLocationService location = service(
      platform: BackupPlatform.windows,
      external: external,
      documents: documents,
    );

    final BackupFolderResolution resolution =
        await location.resolve(AppSettings(backupFolder: custom.path));

    expect(resolution.usedFallback, isFalse);
    expect(resolution.folder, custom.path);
    expect(Directory(custom.path).existsSync(), isTrue);
  });

  test('an unwritable custom folder falls back with a warning without crash',
      () async {
    final Directory external = Directory(p.join(tempDir.path, 'external'));
    final Directory documents = Directory(p.join(tempDir.path, 'documents'));
    final File blocker = File(p.join(tempDir.path, 'not_a_folder'))
      ..writeAsStringSync('x');
    final String badFolder = p.join(blocker.path, 'child');
    final BackupLocationService location = service(
      platform: BackupPlatform.windows,
      external: external,
      documents: documents,
    );

    final String? error = await location.validateFolder(badFolder);
    expect(error, isNotNull);
    expect(error, contains('نوشتن'));

    final BackupFolderResolution resolution =
        await location.resolve(AppSettings(backupFolder: badFolder));

    expect(resolution.usedFallback, isTrue);
    expect(resolution.warning, isNotNull);
    expect(resolution.folder, p.join(documents.path, 'TimePersoneliBackups'));
    expect(Directory(resolution.folder).existsSync(), isTrue);
  });

  test('validateFolder uses a write/delete probe and leaves no probe file',
      () async {
    final Directory probeDir = Directory(p.join(tempDir.path, 'probe'));
    final BackupLocationService location = service(
      platform: BackupPlatform.windows,
      external: Directory(p.join(tempDir.path, 'external')),
      documents: Directory(p.join(tempDir.path, 'documents')),
    );

    expect(await location.validateFolder(probeDir.path), isNull);
    expect(File(p.join(probeDir.path, '.write_test')).existsSync(), isFalse);
    expect(await location.validateFolder('   '), isNotNull);
  });
}
