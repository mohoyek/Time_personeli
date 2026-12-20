import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/core/leave_report.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/work_day.dart';

/// Section 6: yearly leave report filtering and balance.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  WorkDay leaveDay(DateTime date, LeaveType? type) => WorkDay(
        date: date,
        leaveType: type,
        updatedAt: DateTime(2025, 1, 1),
      );

  final List<DateTime> y1404m1 = const JalaliMonth(1404, 1).days;
  final List<DateTime> y1404m3 = const JalaliMonth(1404, 3).days;
  final List<DateTime> y1403m12 = const JalaliMonth(1403, 12).days;

  test('counts only entitled paid leave for used and remaining', () {
    final List<WorkDay> rows = <WorkDay>[
      leaveDay(y1404m1[0], LeaveType.paid),
      leaveDay(y1404m1[1], LeaveType.paid),
      leaveDay(y1404m1[2], LeaveType.sick),
      leaveDay(y1404m1[3], LeaveType.unpaid),
      leaveDay(y1404m1[4], null),
    ];
    final LeaveYearReport report = buildLeaveReport(
      year: 1404,
      annualLeaveDays: 26,
      workDays: rows,
    );
    expect(report.entitlementDays, 26);
    expect(report.usedDays, 2);
    expect(report.remainingDays, 24);
    expect(report.isNegative, isFalse);
    expect(report.sickDays, 1);
    expect(report.unpaidDays, 1);
    expect(report.monthlyUsage, hasLength(1));
    expect(report.monthlyUsage.single.month, 1);
    expect(report.monthlyUsage.single.usedDays, 2);
  });

  test('year filtering ignores other years and builds monthly breakdown', () {
    final List<WorkDay> rows = <WorkDay>[
      leaveDay(y1404m1[0], LeaveType.paid),
      leaveDay(y1404m3[0], LeaveType.paid),
      leaveDay(y1404m3[1], LeaveType.paid),
      leaveDay(y1403m12[0], LeaveType.paid),
      leaveDay(y1403m12[1], LeaveType.unpaid),
    ];
    final LeaveYearReport report1404 = buildLeaveReport(
      year: 1404,
      annualLeaveDays: 26,
      workDays: rows,
    );
    expect(report1404.usedDays, 3);
    expect(report1404.remainingDays, 23);
    expect(
      report1404.monthlyUsage
          .map((LeaveMonthUsage u) => <int>[u.month, u.usedDays])
          .toList(),
      <List<int>>[
        <int>[1, 1],
        <int>[3, 2],
      ],
    );

    final LeaveYearReport report1403 = buildLeaveReport(
      year: 1403,
      annualLeaveDays: 26,
      workDays: rows,
    );
    expect(report1403.usedDays, 1);
    expect(report1403.remainingDays, 25);
    expect(report1403.unpaidDays, 1);
    expect(report1403.monthlyUsage.single.month, 12);
  });

  test('remaining can be negative', () {
    final LeaveYearReport report = buildLeaveReport(
      year: 1404,
      annualLeaveDays: 2,
      workDays: <WorkDay>[
        leaveDay(y1404m1[0], LeaveType.paid),
        leaveDay(y1404m1[1], LeaveType.paid),
        leaveDay(y1404m1[2], LeaveType.paid),
      ],
    );
    expect(report.usedDays, 3);
    expect(report.remainingDays, -1);
    expect(report.isNegative, isTrue);
  });

  test('year list contains leave years plus the current year, newest first',
      () {
    final List<WorkDay> rows = <WorkDay>[
      leaveDay(y1404m1[0], LeaveType.paid),
      leaveDay(y1403m12[0], LeaveType.sick),
      // Rows without a leave type do not add a year.
      leaveDay(const JalaliMonth(1401, 1).days[0], null),
      leaveDay(const JalaliMonth(1402, 1).days[0], null),
    ];
    final List<int> years = leaveYears(rows, currentYear: 1405);
    expect(years, <int>[1405, 1404, 1403]);
    expect(leaveYears(rows, currentYear: 1403), <int>[1404, 1403]);
  });

  test('repository returns only leave rows across years', () async {
    final Directory tempDir =
        Directory.systemTemp.createTempSync('time_personeli_leave_report_');
    final AppDatabase database =
        await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
    addTearDown(() async {
      await database.close();
      tempDir.deleteSync(recursive: true);
    });
    final Repository repository = Repository(database);
    await repository.upsertWorkDay(
      WorkDay(
        date: y1404m1[0],
        leaveType: LeaveType.paid,
        updatedAt: DateTime(2025, 1, 1),
      ),
    );
    await repository.upsertWorkDay(
      WorkDay(
        date: y1404m3[0],
        leaveType: LeaveType.sick,
        updatedAt: DateTime(2025, 1, 1),
      ),
    );
    await repository.upsertWorkDay(
      WorkDay(
        date: y1403m12[0],
        leaveType: LeaveType.unpaid,
        updatedAt: DateTime(2025, 1, 1),
      ),
    );
    await repository.upsertWorkDay(
      WorkDay(
        date: y1404m1[1],
        regularHours: 8,
        updatedAt: DateTime(2025, 1, 1),
      ),
    );

    final List<WorkDay> rows = await repository.workDaysWithLeave();
    expect(rows, hasLength(3));
    expect(rows.every((WorkDay day) => day.leaveType != null), isTrue);
    expect(
      leaveYears(rows, currentYear: 1404),
      <int>[1404, 1403],
    );
    final LeaveYearReport report = buildLeaveReport(
      year: 1404,
      annualLeaveDays: 26,
      workDays: rows,
    );
    expect(report.usedDays, 1);
    expect(report.sickDays, 1);
    expect(report.unpaidDays, 0);
  });
}
