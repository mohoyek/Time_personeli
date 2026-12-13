import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/database_factory_setup.dart';
import 'data/repository.dart';
import 'providers/app_providers.dart';
import 'services/backup_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Windows/macOS/Linux need the FFI SQLite factory; Android/iOS use sqflite.
  setUpDatabaseFactory();

  final AppDatabase database = await AppDatabase.open();
  final Repository repository = Repository(database);
  await repository.ensureSeedData();

  runApp(
    ProviderScope(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
      ],
      child: const TimePersoneliApp(),
    ),
  );

  // Daily automatic backup. A failure must never block the app.
  unawaited(
    BackupService(repository)
        .runAutoBackupIfNeeded()
        .catchError((Object _) => null),
  );
}
