import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/attendance_service.dart';
import 'package:time_personeli/services/month_payroll_service.dart';

/// Attendance maths and the hybrid month are pure Dart, so they are pinned
/// here without a database or a real clock.
void main() {
  AttendanceDay day(int start, int end, {int rest = 0}) => AttendanceDay(
        clockInMinutes: start,
        clockOutMinutes: end,
        breakMinutes: rest,
      );

  group('AttendanceDay', () {
    test('a normal day subtracts the break', () {
      final AttendanceDay value = day(8 * 60, 17 * 60, rest: 60);
      expect(value.rawMinutes, 540); // 9 hours
      expect(value.workedMinutes, 480); // 8 hours
      expect(value.isOvernight, isFalse);
      expect(value.looksWrong, isFalse);
    });

    test('an overnight shift adds a full day', () {
      final AttendanceDay value = day(22 * 60, 6 * 60);
      expect(value.isOvernight, isTrue);
      expect(value.rawMinutes, 480);
      expect(value.workedMinutes, 480);
    });

    test('a break can only reduce the day to zero', () {
      final AttendanceDay value = day(8 * 60, 9 * 60, rest: 120);
      expect(value.workedMinutes, 0);
    });

    test('equal times are flagged as a likely typo', () {
      final AttendanceDay value = day(8 * 60, 8 * 60);
      expect(value.hasSameTime, isTrue);
      expect(value.looksWrong, isTrue);
      expect(value.workedMinutes, 0);
    });

    test('more than 16 hours is flagged but still counted', () {
      final AttendanceDay value = day(6 * 60, 23 * 60);
      expect(value.workedMinutes, 17 * 60);
      expect(value.looksWrong, isTrue);
    });

    test('daily requirement splits regular and overtime minutes', () {
      final AttendanceDay value = day(8 * 60, 20 * 60, rest: 60);
      expect(value.workedMinutes, 660); // 11 hours
      expect(value.regularMinutes(480), 480);
      expect(value.overtimeMinutesForDailyBasis(480), 180);
    });

    test('a short day has a shortfall and no overtime', () {
      final AttendanceDay value = day(8 * 60, 14 * 60);
      expect(value.workedMinutes, 360);
      expect(value.regularMinutes(480), 360);
      expect(value.overtimeMinutesForDailyBasis(480), 0);
    });
  });

  group('formatMinutes', () {
    test('uses full Persian text', () {
      expect(formatMinutes(0), '۰ دقیقه');
      expect(formatMinutes(45), '۴۵ دقیقه');
      expect(formatMinutes(60), '۱ ساعت');
      expect(formatMinutes(140), '۲ ساعت و ۲۰ دقیقه');
      expect(formatMinutes(1440), '۲۴ ساعت');
      expect(formatMinutes(1500), '۲۵ ساعت');
    });

    test('has a compact H:MM variant', () {
      expect(formatMinutesCompact(0), '۰:۰۰');
      expect(formatMinutesCompact(140), '۲:۲۰');
      expect(formatMinutesCompact(1440), '۲۴:۰۰');
    });

    test('formats a minute of the day as a clock time', () {
      expect(formatClockMinutes(0), '۰۰:۰۰');
      expect(formatClockMinutes(555), '۰۹:۱۵');
      expect(formatClockMinutes(1439), '۲۳:۵۹');
    });
  });

  group('required hours input', () {
    test('hours are stored as minutes', () {
      expect(requiredMinutesFromHoursText('8'), 480);
      expect(requiredMinutesFromHoursText('7.5'), 450);
      expect(requiredMinutesFromHoursText('۷٫۵'), 450);
      expect(requiredMinutesFromHoursText(''), isNull);
    });

    test('existing minutes display as hours and as compact H:MM', () {
      expect(requiredHoursText(480), '۸');
      expect(formatMinutesCompact(480), '۸:۰۰');
      expect(requiredHoursText(450), '۷٫۵');
      expect(formatMinutesCompact(450), '۷:۳۰');
    });

    test('daily hours above 24 are rejected with a Persian error', () {
      expect(dailyRequiredHoursError('24'), isNull);
      expect(dailyRequiredHoursError('8'), isNull);
      final String? error = dailyRequiredHoursError('25');
      expect(error, isNotNull);
      expect(error, contains('۲۴ ساعت'));
    });

    test('monthly hours above 300 are rejected with a Persian error', () {
      expect(monthlyRequiredHoursError('300'), isNull);
      expect(monthlyRequiredHoursError('176'), isNull);
      final String? error = monthlyRequiredHoursError('400');
      expect(error, isNotNull);
      expect(error, contains('۳۰۰ ساعت'));
    });
  });

  group('OvertimeBreakdown', () {
    test('daily basis sums each day above the daily requirement', () {
      final OvertimeBreakdown breakdown = OvertimeBreakdown.compute(
        attendanceWorkedMinutes: <int>[480, 540, 600],
        manualWorkedMinutes: 0,
        manualOvertimeMinutes: 0,
        dailyRequiredMinutes: 480,
        monthlyRequiredMinutes: 10560,
      );
      expect(breakdown.dailyBasisMinutes, 180);
      expect(breakdown.monthlyBasisMinutes, 0);
      expect(breakdown.workedMinutes, 1620);
    });

    test('monthly basis only pays above the monthly requirement', () {
      final OvertimeBreakdown breakdown = OvertimeBreakdown.compute(
        attendanceWorkedMinutes: <int>[480, 540, 600],
        manualWorkedMinutes: 0,
        manualOvertimeMinutes: 0,
        dailyRequiredMinutes: 480,
        monthlyRequiredMinutes: 1500,
      );
      expect(breakdown.dailyBasisMinutes, 180);
      expect(breakdown.monthlyBasisMinutes, 120);
      expect(breakdown.minutesFor(OvertimeBasis.daily), 180);
      expect(breakdown.minutesFor(OvertimeBasis.monthly), 120);
    });

    test('manual days keep their own overtime in both bases', () {
      final OvertimeBreakdown breakdown = OvertimeBreakdown.compute(
        attendanceWorkedMinutes: <int>[540],
        manualWorkedMinutes: 480 + 60,
        manualOvertimeMinutes: 60,
        dailyRequiredMinutes: 480,
        monthlyRequiredMinutes: 10560,
      );
      expect(breakdown.dailyBasisMinutes, 120); // 60 attendance + 60 manual
      expect(breakdown.monthlyBasisMinutes, 60);
      expect(breakdown.workedMinutes, 1080);
    });
  });

  group('AttendanceMonth', () {
    WorkDay attendanceDay(DateTime date, int start, int end) => WorkDay(
          date: date,
          clockInMinutes: start,
          clockOutMinutes: end,
          updatedAt: DateTime(2025, 1, 1),
        );

    WorkDay manualDay(DateTime date, {double regular = 8, int overtime = 0}) =>
        WorkDay(
          date: date,
          regularHours: regular,
          overtimeMinutes: overtime,
          updatedAt: DateTime(2025, 1, 1),
        );

    test('attendance rows become regular hours capped at the daily need', () {
      final AttendanceMonth month = AttendanceMonth.fromDays(
        <WorkDay>[
          attendanceDay(DateTime(2025, 12, 1), 8 * 60, 20 * 60),
        ],
        settings: const AppSettings(),
      );

      expect(month.attendanceDayCount, 1);
      expect(month.manualDayCount, 0);
      expect(month.engineDays.single.regularHours, 8);
      expect(month.engineDays.single.overtimeMinutes, 0);
      expect(month.breakdown.dailyBasisMinutes, 240); // 12h - 8h
    });

    test('a hybrid month keeps manual values and adds attendance', () {
      final AppSettings settings = const AppSettings();
      final AttendanceMonth month = AttendanceMonth.fromDays(
        <WorkDay>[
          manualDay(DateTime(2025, 12, 1), regular: 8, overtime: 120),
          attendanceDay(DateTime(2025, 12, 2), 8 * 60, 18 * 60),
        ],
        settings: settings,
      );

      expect(month.attendanceDayCount, 1);
      expect(month.manualDayCount, 1);
      expect(month.engineDays.first.regularHours, 8);
      expect(month.engineDays.first.overtimeMinutes, 0);
      expect(month.breakdown.dailyBasisMinutes, 120 + 120);
    });

    test('the default break from settings applies when the row has none', () {
      final AttendanceMonth month = AttendanceMonth.fromDays(
        <WorkDay>[
          attendanceDay(DateTime(2025, 12, 1), 8 * 60, 16 * 60),
        ],
        settings: const AppSettings(defaultBreakMinutes: 30),
      );
      expect(month.breakdown.workedMinutes, 450);
    });

    test('a row break overrides the default', () {
      final AttendanceMonth month = AttendanceMonth.fromDays(
        <WorkDay>[
          attendanceDay(DateTime(2025, 12, 1), 8 * 60, 16 * 60)
              .copyWith(breakMinutes: 60),
        ],
        settings: const AppSettings(defaultBreakMinutes: 30),
      );
      expect(month.breakdown.workedMinutes, 420);
    });
  });
}
