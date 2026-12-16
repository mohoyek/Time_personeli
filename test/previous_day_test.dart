import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/work_day.dart';

/// Previous-day lookup used by «کپی از روز قبل».
void main() {
  late Directory tempDir;
  late AppDatabase database;
  late Repository repository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('time_personeli_prev_');
    database = await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
    repository = Repository(database);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  test('an existing manual previous day is returned with its values', () async {
    final DateTime day = DateTime(2025, 12, 3);
    await repository.upsertWorkDay(
      WorkDay(
        date: day,
        regularHours: 8,
        overtimeMinutes: 95,
        nightHours: 1.5,
        leaveType: LeaveType.paid,
        missionId: null,
        note: 'روز قبل',
        updatedAt: DateTime(2025, 12, 3, 18),
      ),
    );

    final WorkDay? previous =
        await repository.workDayBefore(DateTime(2025, 12, 4));
    expect(previous, isNotNull);
    expect(previous!.date, day);
    expect(previous.regularHours, 8);
    expect(previous.overtimeMinutes, 95);
    expect(previous.nightHours, 1.5);
    expect(previous.leaveType, LeaveType.paid);
    expect(previous.note, 'روز قبل');
  });

  test('a missing previous day returns null', () async {
    final WorkDay? previous =
        await repository.workDayBefore(DateTime(2025, 12, 4));
    expect(previous, isNull);
  });

  test('an attendance row keeps clock-in, clock-out and break', () async {
    await repository.upsertWorkDay(
      WorkDay(
        date: DateTime(2025, 12, 9),
        clockInMinutes: 8 * 60,
        clockOutMinutes: 17 * 60,
        breakMinutes: 45,
        updatedAt: DateTime(2025, 12, 9, 18),
      ),
    );
    final WorkDay? previous =
        await repository.workDayBefore(DateTime(2025, 12, 10));
    expect(previous, isNotNull);
    expect(previous!.isAttendance, isTrue);
    expect(previous.clockInMinutes, 480);
    expect(previous.clockOutMinutes, 1020);
    expect(previous.breakMinutes, 45);
  });

  test('a manual row without clock times is not an attendance row', () async {
    await repository.upsertWorkDay(
      WorkDay(
        date: DateTime(2025, 12, 11),
        regularHours: 7,
        updatedAt: DateTime(2025, 12, 11, 18),
      ),
    );
    final WorkDay? previous =
        await repository.workDayBefore(DateTime(2025, 12, 12));
    expect(previous, isNotNull);
    expect(previous!.isAttendance, isFalse);
    expect(previous.clockInMinutes, isNull);
    expect(previous.clockOutMinutes, isNull);
    expect(previous.regularHours, 7);
  });

  test('cross-month boundary: first day looks at the last day of previous month',
      () async {
    expect(
      Repository.previousDayDate(DateTime(2025, 12, 1)),
      DateTime(2025, 11, 30),
    );
    expect(
      Repository.previousDayDate(DateTime(2025, 1, 1)),
      DateTime(2024, 12, 31),
    );

    // First day of a Jalali month looks at the last day of the previous
    // Jalali month.
    final DateTime firstOfMonth = const JalaliMonth(1404, 10).firstDay;
    final DateTime lastOfPreviousMonth = const JalaliMonth(1404, 9).lastDay;
    expect(Repository.previousDayDate(firstOfMonth), lastOfPreviousMonth);

    await repository.upsertWorkDay(
      WorkDay(
        date: lastOfPreviousMonth,
        regularHours: 8,
        overtimeMinutes: 30,
        note: 'آخر ماه قبل',
        updatedAt: DateTime(2025, 1, 1),
      ),
    );
    final WorkDay? previous = await repository.workDayBefore(firstOfMonth);
    expect(previous, isNotNull);
    expect(previous!.date, lastOfPreviousMonth);
    expect(previous.overtimeMinutes, 30);
    expect(previous.note, 'آخر ماه قبل');
  });
}
