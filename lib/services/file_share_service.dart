import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Writes an export to the temp folder and hands it to the system share sheet.
///
/// Windows opens the share dialog (or fails gracefully); Android and iOS show
/// the native sheet where the user can save to Files, Drive or a printer app.
class FileShareService {
  const FileShareService();

  Future<String> saveToTemp(String fileName, List<int> bytes) async {
    final Directory dir = await getTemporaryDirectory();
    final File file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<bool> shareFile(String path, {String? subject}) async {
    try {
      await Share.shareXFiles(<XFile>[XFile(path)], subject: subject);
      return true;
    } catch (_) {
      return false;
    }
  }
}
