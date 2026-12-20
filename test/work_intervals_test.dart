import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:time_personeli/core/work_intervals.dart';
import 'package:time_personeli/data/app_database.dart';
import 'package:time_personeli/data/repository.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/models/work_interval.dart';
import 'package:time_personeli/services/attendance_service.dart';

/// Section 3: multiple floating intervals, overnight and break handling,
/// validation and persistence.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  WorkInterval interval(int startHour, int endHour, {int startMin = 0}) =>
      WorkInterval(
        workDate: DateTime(2025, 12, 6),
        startMinutes: startHour * 60 + startMin,
        endMinutes: endHour * 60,
        createdAt: DateTime(2025, 1, 1),
      );

  group('interval totals', () {
    test('two intervals minus the day break', () {
      final List<WorkInterval> intervals = <WorkInterval>[
        interval(8, 12), // 240
        interval(13, 17), // 240
      ];
      expect(totalWorkedMinutes(intervals, breakMinutes: 30), 450);
      expect(formatIntervalsCompact(intervals), '۰۸:۰۰-۱۲:۰۰، ۱۳:۰۰-۱۷:۰۰');
    });

    test('overnight interval adds a full day and keeps the break', () {
      final WorkInterval overnight = interval(22, 6); // 480
      expect(overnight.isOvernight, isTrue);
      expect(overnight.rawMinutes, 480);
      final List<WorkInterval> intervals = <WorkInterval>[
        overnight,
        interval(9, 11), // 120
      ];
      expect(hasOvernightIntervals(intervals), isTrue);
      expect(totalWorkedMinutes(intervals, breakMinutes: 60), 540);
    });

    test('break can only reduce the day to zero', () {
      expect(
        totalWorkedMinutes(<WorkInterval>[interval(8, 9)], breakMinutes: 120),
        0,
      );
    });

    test('WorkDay uses intervals over legacy clock columns', () {
      final WorkDay day = WorkDay(
        date: DateTime(2025, 12, 6),
        breakMinutes: 30,
        clockInMinutes: 7 * 60,
        clockOutMinutes: 8 * 60,
        intervals: <WorkInterval>[interval(8, 12), interval(13, 17)],
        updatedAt: DateTime(2025, 1, 1),
      );
      expect(day.isAttendance, isTrue);
      expect(day.hasIntervals, isTrue);
      final AttendanceDay? attendance =
          day.attendance(fallbackBreakMinutes: 0);
      expect(attendance, isNotNull);
      expect(attendance!.usesIntervals, isTrue);
      expect(attendance.workedMinutes, 450);
      expect(day.displayWorkedMinutes(fallbackBreakMinutes: 0), 450);
    });

    test('floating day with one overnight interval reports night shift', () {
      final WorkDay day = WorkDay(
        date: DateTime(2025, 12, 6),
        intervals: <WorkInterval>[interval(22, 6)],
        updatedAt: DateTime(2025, 1, 1),
      );
      final AttendanceDay? attendance =
          day.attendance(fallbackBreakMinutes: 0);
      expect(attendance!.isOvernight, isTrue);
      expect(attendance.workedMinutes, 480);
      expect(attendance.looksWrong, isFalse);
    });
  });

  group('interval validation', () {
    test('empty and incomplete rows are rejected', () {
      expect(
        validateIntervalDrafts(const <IntervalDraft>[IntervalDraft()]),
        contains('خالی'),
      );
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 480),
        ]),
        contains('کامل'),
      );
    });

    test('equal start and end is rejected', () {
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 480, endMinutes: 480),
        ]),
        contains('یکی'),
      );
    });

    test('overlapping intervals are rejected', () {
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 8 * 60, endMinutes: 12 * 60),
          IntervalDraft(startMinutes: 11 * 60, endMinutes: 13 * 60),
        ]),
        contains('هم‌پوشانی'),
      );
    });

    test('an overnight interval overlapping an early interval is rejected', () {
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 22 * 60, endMinutes: 6 * 60),
          IntervalDraft(startMinutes: 5 * 60, endMinutes: 7 * 60),
        ]),
        contains('هم‌پوشانی'),
      );
    });

    test('touching and overnight intervals are allowed', () {
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 8 * 60, endMinutes: 12 * 60),
          IntervalDraft(startMinutes: 12 * 60, endMinutes: 14 * 60),
        ]),
        isNull,
      );
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 22 * 60, endMinutes: 6 * 60),
          IntervalDraft(startMinutes: 6 * 60, endMinutes: 8 * 60),
        ]),
        isNull,
      );
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 9 * 60, endMinutes: 10 * 60),
          IntervalDraft(startMinutes: 22 * 60, endMinutes: 6 * 60),
        ]),
        isNull,
      );
      expect(
        validateIntervalDrafts(const <IntervalDraft>[
          IntervalDraft(startMinutes: 22 * 60, endMinutes: 6 * 60),
        ]),
        isNull,
      );
    });

    test('live draft total ignores incomplete rows', () {
      expect(
        totalDraftWorkedMinutes(
          const <IntervalDraft>[
            IntervalDraft(startMinutes: 8 * 60, endMinutes: 12 * 60),
            IntervalDraft(startMinutes: 13 * 60),
            IntervalDraft(startMinutes: 22 * 60, endMinutes: 6 * 60),
          ],
          breakMinutes: 30,
        ),
        240 + 480 - 30,
      );
    });
  });

  group('repository intervals', () {
    late Directory tempDir;
    late AppDatabase database;
    late Repository repository;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('time_personeli_int_');
      database =
          await AppDatabase.open(path: p.join(tempDir.path, 'test.db'));
      repository = Repository(database);
    });

    tearDown(() async {
      await database.close();
      tempDir.deleteSync(recursive: true);
    });

    test('saves, loads and replaces intervals with the day', () async {
      final DateTime date = DateTime(2025, 12, 6);
      final List<WorkInterval> intervals = <WorkInterval>[
        WorkInterval(
          workDate: date,
          startMinutes: 8 * 60,
          endMinutes: 12 * 60,
          createdAt: DateTime(2025, 1, 1),
        ),
        WorkInterval(
          workDate: date,
          startMinutes: 13 * 60,
          endMinutes: 17 * 60,
          createdAt: DateTime(2025, 1, 1),
        ),
      ];
      await repository.saveWorkDayWithIntervals(
        WorkDay(
          date: date,
          breakMinutes: 30,
          intervals: intervals,
          updatedAt: DateTime(2025, 1, 1),
        ),
        intervals,
      );

      final WorkDay? loaded = await repository.workDayOn(date);
      expect(loaded, isNotNull);
      expect(loaded!.intervals, hasLength(2));
      expect(loaded.intervals[0].startMinutes, 480);
      expect(loaded.intervals[0].endMinutes, 720);
      expect(loaded.intervals[1].startMinutes, 780);
      expect(loaded.breakMinutes, 30);
      expect(loaded.clockInMinutes, isNull);
      expect(loaded.isAttendance, isTrue);
      expect(loaded.displayWorkedMinutes(fallbackBreakMinutes: 0), 450);

      final List<WorkDay> month = await repository.workDaysBetween(
        DateTime(2025, 12, 1),
        DateTime(2025, 12, 31),
      );
      expect(month.single.intervals, hasLength(2));

      // Replacing the day's intervals removes the old rows.
      await repository.saveWorkIntervals(date, <WorkInterval>[
        WorkInterval(
          workDate: date,
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
          createdAt: DateTime(2025, 1, 2),
        ),
      ]);
      expect(await repository.intervalsOn(date), hasLength(1));
      expect((await repository.intervalsOn(date)).single.startMinutes, 540);

      await repository.deleteWorkDay(date);
      expect(await repository.intervalsOn(date), isEmpty);
      expect(await repository.workDayOn(date), isNull);
    });
  });
}
