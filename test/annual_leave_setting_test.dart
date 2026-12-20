import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/leave_balance.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/providers/app_providers.dart';
import 'package:time_personeli/ui/screens/settings_screen.dart';
import 'package:time_personeli/ui/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('annual leave setting', () {
    test('defaults to 26 days and persists the annual_leave_days key', () {
      expect(const AppSettings().annualLeaveDays, 26);
      expect(const AppSettings().toKeyValue()['annual_leave_days'], '26');
      expect(
        AppSettings.fromKeyValue(<String, String>{}).annualLeaveDays,
        26,
      );
      expect(
        AppSettings.fromKeyValue(<String, String>{'annual_leave_days': '30'})
            .annualLeaveDays,
        30,
      );
      // Invalid or out-of-range stored values fall back to the default.
      expect(
        AppSettings.fromKeyValue(<String, String>{'annual_leave_days': '0'})
            .annualLeaveDays,
        26,
      );
      expect(
        AppSettings.fromKeyValue(<String, String>{'annual_leave_days': '99'})
            .annualLeaveDays,
        26,
      );
      // Old settings keys stay readable and are written back unchanged.
      final AppSettings old = AppSettings.fromKeyValue(<String, String>{
        'daily_required_minutes': '450',
        'monthly_required_minutes': '9000',
      });
      expect(old.dailyRequiredMinutes, 450);
      expect(old.monthlyRequiredMinutes, 9000);
      expect(old.toKeyValue()['daily_required_minutes'], '450');
      expect(old.toKeyValue()['monthly_required_minutes'], '9000');
    });

    test('JSON round trip keeps the annual leave days', () {
      const AppSettings settings = AppSettings(annualLeaveDays: 28);
      final AppSettings decoded = AppSettings.decode(settings.encode());
      expect(decoded.annualLeaveDays, 28);
    });

    test('validation rejects zero, negative, non-integer and above 60', () {
      expect(annualLeaveDaysError('26'), isNull);
      expect(annualLeaveDaysError('1'), isNull);
      expect(annualLeaveDaysError('60'), isNull);
      expect(annualLeaveDaysError('۳۰'), isNull);

      expect(annualLeaveDaysError(''), isNotNull);
      expect(annualLeaveDaysError('0'), contains('صفر'));
      expect(annualLeaveDaysError('-3'), contains('صفر'));
      expect(annualLeaveDaysError('61'), contains('۶۰'));
      expect(annualLeaveDaysError('2.5'), contains('صحیح'));
    });
  });

  group('settings screen', () {
    late Directory tempDir;
    late AppDatabase database;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('time_personeli_settings_');
      database = await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
    });

    tearDown(() async {
      await database.close();
      tempDir.deleteSync(recursive: true);
    });

    testWidgets('shows annual leave and no old required-hours fields',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 3600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(database),
            ],
            child: MaterialApp(
              theme: buildAppTheme(Brightness.light),
              home: const Directionality(
                textDirection: TextDirection.rtl,
                child: SettingsScreen(),
              ),
            ),
          ),
        );
        // The settings screen reads the database asynchronously. Give the
        // real (non-fake) database future time to finish, then rebuild.
        for (int i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          await tester.pump();
          if (find.text('سهمیه مرخصی سالانه (روز)').evaluate().isNotEmpty) {
            break;
          }
        }
      });
      await tester.pump();

      expect(find.text('سهمیه مرخصی سالانه (روز)'), findsOneWidget);
      expect(find.text('موظفی روزانه (ساعت)'), findsNothing);
      expect(find.text('موظفی ماهانه (ساعت)'), findsNothing);
    });
  });
}
