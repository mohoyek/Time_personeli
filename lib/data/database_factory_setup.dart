import 'dart:io';

import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

/// Configures SQLite for desktop. Android and iOS use the bundled sqflite
/// plugin and need no setup.
///
/// Call this once, before `runApp`, and also from tests that touch the DB.
void setUpDatabaseFactory() {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    ffi.sqfliteFfiInit();
    sqflite.databaseFactory = ffi.databaseFactoryFfi;
  }
}
