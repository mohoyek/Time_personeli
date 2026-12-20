import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/law_version.dart';
import 'package:time_personeli/models/mission.dart';
import 'package:time_personeli/providers/app_providers.dart';
import 'package:time_personeli/services/attendance_service.dart';
import 'package:time_personeli/ui/theme.dart';
import 'package:time_personeli/ui/widgets/day_entry_sheet.dart';

/// Section 4: day sheet visibility for floating/manual mode and shift selector.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;
  late AppDatabase database;
  late Repository repository;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_sheet_');
    database = await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
    repository = Repository(database);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<void> seed({
    required WorkEntryMode mode,
    required bool shiftWorkEnabled,
  }) async {
    await repository.saveSettings(AppSettings(workEntryMode: mode));
    await repository.insertLawVersion(
      LawVersion(
        label: 'قانون آزمایشی',
        effectiveFrom: DateTime(2025, 3, 21),
        parameters: LawParameters.initial().copyWith(
          shiftWorkEnabled: shiftWorkEnabled,
          shiftWorkMorningRate: 0.10,
          shiftWorkEveningRate: 0.15,
          shiftWorkNightRate: 0.20,
        ),
        createdAt: DateTime(2025, 3, 21),
      ),
    );
  }

  Future<void> pumpSheet(
    WidgetTester tester, {
    required String waitFor,
  }) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
          monthMissionsProvider.overrideWith(
            (Ref ref) async => const <Mission>[],
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: DayEntrySheet(date: DateTime(2025, 12, 6)),
            ),
          ),
        ),
      ),
    );
    for (int i = 0; i < 60; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
      if (find.text(waitFor).evaluate().isNotEmpty) break;
    }
    await tester.pump();
  }

  Future<void> unmountSheet(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  Finder oldNightField() => find.byWidgetPredicate(
        (Widget widget) =>
            widget is TextField && widget.decoration?.labelText == 'شب‌کاری',
      );

  testWidgets('floating mode hides manual hours, overtime and old night input',
      (WidgetTester tester) async {
    await seed(mode: WorkEntryMode.attendance, shiftWorkEnabled: true);
    await pumpSheet(tester, waitFor: 'بازه‌های کارکرد');

    expect(find.text('بازه‌های کارکرد'), findsOneWidget);
    expect(find.text('افزودن بازه'), findsOneWidget);
    expect(find.text('استراحت (دقیقه)'), findsOneWidget);
    expect(find.text('ساعت عادی'), findsNothing);
    expect(find.text('اضافه‌کاری (دقیقه)'), findsNothing);
    expect(oldNightField(), findsNothing);
    // Shift selector is shown in floating mode when shift work is enabled.
    expect(find.text('نوبت‌کاری'), findsOneWidget);
    await unmountSheet(tester);
  });

  testWidgets('manual mode shows hours, overtime and shift selector',
      (WidgetTester tester) async {
    await seed(mode: WorkEntryMode.manual, shiftWorkEnabled: true);
    await pumpSheet(tester, waitFor: 'ساعت عادی');

    expect(find.text('ساعت عادی'), findsOneWidget);
    expect(find.text('اضافه‌کاری (دقیقه)'), findsOneWidget);
    expect(find.text('نوبت‌کاری'), findsOneWidget);
    expect(oldNightField(), findsNothing);
    await unmountSheet(tester);
  });

  testWidgets('shift selector is hidden when shift work is disabled',
      (WidgetTester tester) async {
    await seed(mode: WorkEntryMode.manual, shiftWorkEnabled: false);
    await pumpSheet(tester, waitFor: 'ساعت عادی');

    expect(find.text('ساعت عادی'), findsOneWidget);
    expect(find.text('اضافه‌کاری (دقیقه)'), findsOneWidget);
    expect(find.text('نوبت‌کاری'), findsNothing);
    expect(oldNightField(), findsNothing);
    await unmountSheet(tester);
  });
}
