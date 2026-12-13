import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/database_factory_setup.dart';
import 'data/repository.dart';
import 'providers/app_providers.dart';
import 'services/backup_service.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Windows/macOS/Linux need the FFI SQLite factory; Android/iOS use sqflite.
  setUpDatabaseFactory();

  // The first frame is drawn at once. Opening the database, running the
  // migration and seeding the default rules happen while [_StartupGate] shows
  // a light splash, so the native splash is not held by database work.
  runApp(const _StartupGate());
}

/// Runs startup work off the first frame, then hands the database to the app.
class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  late final Future<AppDatabase> _startup = _bootstrap();

  Future<AppDatabase> _bootstrap() async {
    final AppDatabase database = await AppDatabase.open();
    final Repository repository = Repository(database);
    await repository.ensureSeedData();

    // Daily automatic backup. A failure must never block the app, so it runs
    // after the database is ready and its errors are swallowed.
    unawaited(
      BackupService(repository)
          .runAutoBackupIfNeeded()
          .catchError((Object _) => null),
    );

    return database;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppDatabase>(
      future: _startup,
      builder: (BuildContext context, AsyncSnapshot<AppDatabase> snapshot) {
        final AppDatabase? database = snapshot.data;
        if (database == null) {
          return _SplashScreen(error: snapshot.error);
        }
        return ProviderScope(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(database),
          ],
          child: const TimePersoneliApp(),
        );
      },
    );
  }
}

/// Lightweight splash shown while the database opens. It uses the brand colour
/// only, so it needs no fonts or asset bundle.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen({this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      home: Scaffold(
        backgroundColor: AppColors.seed,
        body: Center(
          child: error == null
              ? const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Color(0xFFFFFFFF),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'اجرای برنامه ناموفق بود: $error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 12,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
