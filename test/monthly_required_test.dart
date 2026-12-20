import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/core/payroll_requirements.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/law_version.dart';
import 'package:time_personeli/models/monthly_calc.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/attendance_service.dart';
import 'package:time_personeli/services/month_payroll_service.dart';

/// Section 2: per-month required hours, working-day derivation, overtime
/// bases with the derived daily requirement and snapshot fields.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('required setting key and prefill', () {
    test('key uses YYYY-MM', () {
      expect(
        monthlyRequiredSettingKey(const JalaliMonth(1404, 1)),
        'monthly_required_minutes_1404-01',
      );
      expect(
        monthlyRequiredSettingKey(const JalaliMonth(1404, 12)),
        'monthly_required_minutes_1404-12',
      );
    });

    test('persists per month, prefills previous month, else 176 hours',
        () async {
      final Directory tempDir =
          Directory.systemTemp.createTempSync('time_personeli_req_');
      final AppDatabase database =
          await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
      addTearDown(() async {
        await database.close();
        tempDir.deleteSync(recursive: true);
      });
      final Repository repository = Repository(database);
      const JalaliMonth month = JalaliMonth(1404, 9);

      expect(await repository.monthlyRequiredMinutesFor(month), 10560);
      expect(
        await repository.monthlyRequiredMinutesFor(const JalaliMonth(1403, 1)),
        10560,
      );

      await repository.saveMonthlyRequiredMinutes(month.previous, 10000);
      // No value for 1404-09: prefill from 1404-08.
      expect(await repository.monthlyRequiredMinutesFor(month), 10000);
      expect(
        await repository.readMonthlyRequiredMinutes(month),
        isNull,
      );

      // Its own value wins.
      await repository.saveMonthlyRequiredMinutes(month, 10650);
      expect(await repository.monthlyRequiredMinutesFor(month), 10650);
      // 1404-10 prefills from 1404-09.
      expect(
        await repository.monthlyRequiredMinutesFor(month.next),
        10650,
      );
      expect(
        await repository.readSetting('monthly_required_minutes_1404-09'),
        '10650',
      );
    });
  });

  group('working days and daily requirement', () {
    final JalaliMonth month = JalaliMonth(1404, 1);

    test('counts all non-Friday days minus marked holidays once', () {
      final int fridays = month.days
          .where((DateTime d) => persianWeekdayIndex(d) == 6)
          .length;
      final DateTime fridayDay =
          month.days.firstWhere((DateTime d) => persianWeekdayIndex(d) == 6);
      final DateTime holidayDay =
          month.days.firstWhere((DateTime d) => persianWeekdayIndex(d) != 6);

      final List<WorkDay> days = <WorkDay>[
        WorkDay(
          date: fridayDay,
          isHoliday: true,
          updatedAt: DateTime(2025, 1, 1),
        ),
        WorkDay(
          date: holidayDay,
          isHoliday: true,
          updatedAt: DateTime(2025, 1, 1),
        ),
      ];
      // A Friday marked holiday is not subtracted twice.
      expect(
        workingDaysInMonth(month, days),
        month.length - fridays - 1,
      );
    });

    test('derives daily required from monthly required and working days', () {
      const int monthly = 10650;
      final int working = workingDaysInMonth(month, const <WorkDay>[]);
      final MonthRequirement requirement = deriveMonthRequirement(
        month: month,
        workDays: const <WorkDay>[],
        monthlyRequiredMinutes: monthly,
      );
      expect(requirement.workingDaysCount, working);
      expect(requirement.usedFallback, isFalse);
      expect(requirement.dailyRequiredMinutes, (monthly / working).round());
      expect(
        requirement.dailyRequiredMinutes,
        (monthly / working).round(),
      );
    });

    test('zero working days falls back to 30 days', () {
      final List<WorkDay> allHolidays = <WorkDay>[
        for (final DateTime day in month.days)
          if (persianWeekdayIndex(day) != 6)
            WorkDay(
              date: day,
              isHoliday: true,
              updatedAt: DateTime(2025, 1, 1),
            ),
      ];
      expect(workingDaysInMonth(month, allHolidays), 0);
      final MonthRequirement requirement = deriveMonthRequirement(
        month: month,
        workDays: allHolidays,
        monthlyRequiredMinutes: 10560,
      );
      expect(requirement.usedFallback, isTrue);
      expect(requirement.workingDaysCount, 0);
      expect(requirement.dailyRequiredMinutes, (10560 / 30).round());
    });
  });

  group('overtime bases with derived daily requirement', () {
    test('daily basis uses the derived daily required minutes', () {
      final OvertimeBreakdown breakdown = OvertimeBreakdown.compute(
        attendanceWorkedMinutes: <int>[540, 480, 600],
        dailyBasisWorkedMinutes: <int>[540, 600],
        manualWorkedMinutes: 0,
        manualOvertimeMinutes: 0,
        dailyRequiredMinutes: 360,
        monthlyRequiredMinutes: 10560,
      );
      expect(breakdown.dailyBasisMinutes, (540 - 360) + (600 - 360));
      expect(breakdown.workedMinutes, 1620);
      expect(breakdown.monthlyBasisMinutes, 0);
    });

    test('monthly basis is total above the monthly requirement', () {
      final OvertimeBreakdown breakdown = OvertimeBreakdown.compute(
        attendanceWorkedMinutes: <int>[480, 540, 600],
        dailyBasisWorkedMinutes: <int>[480, 540, 600],
        manualWorkedMinutes: 0,
        manualOvertimeMinutes: 0,
        dailyRequiredMinutes: 480,
        monthlyRequiredMinutes: 1500,
      );
      expect(breakdown.monthlyBasisMinutes, 120);
      expect(breakdown.dailyBasisMinutes, 180);
      expect(breakdown.minutesFor(OvertimeBasis.monthly), 120);
      expect(breakdown.minutesFor(OvertimeBasis.daily), 180);
    });

    test('AttendanceMonth applies custom daily and monthly requirements', () {
      final WorkDay attendance = WorkDay(
        date: DateTime(2025, 12, 6),
        clockInMinutes: 8 * 60,
        clockOutMinutes: 20 * 60,
        updatedAt: DateTime(2025, 1, 1),
      );
      final AttendanceMonth result = AttendanceMonth.fromDays(
        <WorkDay>[attendance],
        settings: const AppSettings(defaultBreakMinutes: 0),
        dailyRequiredMinutes: 360,
        monthlyRequiredMinutes: 1000,
      );
      expect(result.engineDays.single.regularHours, 6);
      expect(result.breakdown.dailyBasisMinutes, 12 * 60 - 360);
      expect(result.breakdown.monthlyBasisMinutes, 0);
      expect(result.breakdown.workedMinutes, 720);
    });
  });

  group('payroll service with per-month requirement', () {
    late Directory tempDir;
    late AppDatabase database;
    late Repository repository;
    late MonthPayrollService service;
    const JalaliMonth month = JalaliMonth(1404, 9);

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('time_personeli_req2_');
      database =
          await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
      repository = Repository(database);
      service = MonthPayrollService(repository);
      await repository.insertLawVersion(
        LawVersion(
          label: 'قانون کار آزمایشی',
          effectiveFrom: DateTime(2025, 3, 21),
          parameters: LawParameters.initial().copyWith(
            baseMonthlySalaryRial: 120000000,
            housingAllowanceRial: 0,
            foodAllowanceRial: 0,
            standardDailyHours: 8,
            taxExemptionMonthlyRial: 0,
          ),
          createdAt: DateTime(2025, 3, 21),
        ),
      );
    });

    tearDown(() async {
      await database.close();
      tempDir.deleteSync(recursive: true);
    });

    DateTime firstWorkingDay() => month.days.firstWhere(
          (DateTime d) => persianWeekdayIndex(d) != 6,
        );

    int secondWorkingDayIndex() {
      int seen = 0;
      for (int i = 0; i < month.length; i++) {
        if (persianWeekdayIndex(month.days[i]) == 6) continue;
        seen += 1;
        if (seen == 2) return i;
      }
      throw StateError('no second working day');
    }

    WorkDay floatingDay(DateTime date, {int start = 8, int end = 17}) =>
        WorkDay(
          date: date,
          clockInMinutes: start * 60,
          clockOutMinutes: end * 60,
          updatedAt: DateTime(2025, 1, 1),
        );

    test('snapshot stores required fields and uses monthly basis', () async {
      await repository.saveSettings(
        const AppSettings(overtimeBasis: OvertimeBasis.monthly),
      );
      final DateTime day1 = firstWorkingDay();
      final DateTime day2 = month.days[secondWorkingDayIndex()];
      await repository.upsertWorkDay(floatingDay(day1));
      await repository.upsertWorkDay(floatingDay(day2));

      // 600 minutes (10 hours): monthly overtime = 1620 - 600 = 1020.
      await repository.saveMonthlyRequiredMinutes(month, 600);
      final MonthRequirement requirement = deriveMonthRequirement(
        month: month,
        workDays: <WorkDay>[
          floatingDay(day1),
          floatingDay(day2),
        ],
        monthlyRequiredMinutes: 600,
      );
      final MonthlyCalc saved = await service.calculateAndSave(month);
      final PayrollResult result = saved.result;
      expect(result.monthlyRequiredMinutes, 600);
      expect(result.workingDaysCount, requirement.workingDaysCount);
      expect(result.dailyRequiredMinutes, requirement.dailyRequiredMinutes);
      expect(result.overtimeBasis, 'monthly');
      expect(result.overtimeMinutes, 1620 - 600);
      expect(result.monthlyBasisOvertimeMinutes, 1620 - 600);
      expect(
        result.dailyBasisOvertimeMinutes,
        2 * (540 - requirement.dailyRequiredMinutes),
      );
      expect(result.workingDaysCount,
          workingDaysInMonth(month, const <WorkDay>[]));
    });

    test('daily basis uses derived daily required minutes', () async {
      await repository.saveSettings(
        const AppSettings(overtimeBasis: OvertimeBasis.daily),
      );
      final DateTime day1 = firstWorkingDay();
      final DateTime day2 = month.days[secondWorkingDayIndex()];
      await repository.upsertWorkDay(floatingDay(day1));
      await repository.upsertWorkDay(floatingDay(day2));
      await repository.saveMonthlyRequiredMinutes(month, 600);
      final int working =
          workingDaysInMonth(month, const <WorkDay>[]);
      final int daily = (600 / working).round();
      final PayrollResult result = await service.calculate(month);
      expect(result.overtimeMinutes, 2 * (540 - daily));
      expect(result.dailyBasisOvertimeMinutes, 2 * (540 - daily));
      expect(result.monthlyBasisOvertimeMinutes, 1620 - 600);
      expect(result.dailyRequiredMinutes, daily);
    });

    test('manual overtime is never changed by the monthly requirement',
        () async {
      await repository.upsertWorkDay(
        WorkDay(
          date: firstWorkingDay(),
          regularHours: 8,
          overtimeMinutes: 90,
          updatedAt: DateTime(2025, 1, 1),
        ),
      );
      await repository.saveMonthlyRequiredMinutes(month, 600);
      final PayrollResult first = await service.calculate(month);
      expect(first.overtimeMinutes, 90);
      expect(first.dailyBasisOvertimeMinutes, 90);
      expect(first.monthlyBasisOvertimeMinutes, 90);

      await repository.saveMonthlyRequiredMinutes(month, 10560);
      final PayrollResult second = await service.calculate(month);
      expect(second.overtimeMinutes, 90);
      expect(second.dailyBasisOvertimeMinutes, 90);
      expect(second.monthlyBasisOvertimeMinutes, 90);
      expect(second.monthlyRequiredMinutes, 10560);
    });

    test('old snapshot without required fields keeps its numbers', () {
      final Map<String, dynamic> oldJson = <String, dynamic>{
        'monthKey': month.key,
        'overtimeMinutes': 140,
        'overtimePayRial': 123456,
        'netPayRial': 1000000,
      };
      final PayrollResult parsed = PayrollResult.fromJson(oldJson);
      expect(parsed.monthlyRequiredMinutes, 0);
      expect(parsed.workingDaysCount, 0);
      expect(parsed.dailyRequiredMinutes, 0);
      expect(parsed.overtimeMinutes, 140);
      expect(parsed.overtimePayRial, 123456);
      expect(parsed.netPayRial, 1000000);
    });
  });
}
