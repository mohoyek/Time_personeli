import '../core/format.dart';
import '../core/labels.dart';
import '../services/attendance_service.dart';
import 'work_interval.dart';

enum LeaveType { paid, sick, unpaid }

/// Shift-work category of one day. [none] means no shift allowance.
enum ShiftType { none, morning, evening, night }

/// One day of the work log. A day is unique by [date].
///
/// Overtime is stored as whole **minutes** (`overtime_minutes`). The payroll
/// engine converts it to hours only to price it, so a value like 140 stays
/// «۲ ساعت و ۲۰ دقیقه» in every screen.
class WorkDay {
  const WorkDay({
    this.id,
    required this.date,
    this.regularHours = 0,
    this.overtimeMinutes = 0,
    this.nightHours = 0,
    this.isHoliday = false,
    this.leaveType,
    this.missionId,
    this.note = '',
    this.clockInMinutes,
    this.clockOutMinutes,
    this.breakMinutes,
    this.shiftType,
    this.intervals = const <WorkInterval>[],
    required this.updatedAt,
  });

  final int? id;
  final DateTime date;
  final double regularHours;
  final int overtimeMinutes;
  final double nightHours;
  final bool isHoliday;
  final LeaveType? leaveType;
  final int? missionId;
  final String note;

  /// Minutes from midnight (0..1439). Null in manual mode.
  final int? clockInMinutes;
  final int? clockOutMinutes;

  /// Per-day break in minutes. Null means "use the default from settings".
  final int? breakMinutes;

  /// Shift-work type of this day. Null or [ShiftType.none] means no shift.
  final ShiftType? shiftType;

  /// Floating-mode intervals of this day. Empty for a manual row. The list
  /// is loaded from `work_intervals` and is not stored on the work_days row.
  final List<WorkInterval> intervals;

  final DateTime updatedAt;

  /// True when this row has floating intervals (or legacy clock values).
  bool get hasIntervals => intervals.isNotEmpty;

  /// A row with intervals (or both legacy clock values) is a floating row,
  /// whatever the current entry mode is. This keeps a hybrid month readable.
  bool get isAttendance =>
      intervals.isNotEmpty ||
      (clockInMinutes != null && clockOutMinutes != null);

  /// Worked minutes for a table or a calendar cell: an attendance row uses its
  /// clock times, a manual row uses its hours plus minutes.
  int displayWorkedMinutes({required int fallbackBreakMinutes}) {
    final AttendanceDay? times =
        attendance(fallbackBreakMinutes: fallbackBreakMinutes);
    if (times != null) return times.workedMinutes;
    return (regularHours * 60).round() + overtimeMinutes;
  }

  /// Attendance numbers of this row, or null for a manual row. Intervals win
  /// over legacy clock columns.
  AttendanceDay? attendance({required int fallbackBreakMinutes}) {
    final int effectiveBreak = breakMinutes ?? fallbackBreakMinutes;
    if (intervals.isNotEmpty) {
      return AttendanceDay.fromIntervals(
        intervals,
        breakMinutes: effectiveBreak,
      );
    }
    final int? start = clockInMinutes;
    final int? end = clockOutMinutes;
    if (start == null || end == null) return null;
    return AttendanceDay(
      clockInMinutes: start,
      clockOutMinutes: end,
      breakMinutes: effectiveBreak,
    );
  }

  /// Overtime in hours, derived from [overtimeMinutes] for pricing and for
  /// hour totals in tables.
  double get overtimeHours => overtimeMinutes / 60;

  bool get isEmptyEntry =>
      regularHours == 0 &&
      overtimeMinutes == 0 &&
      nightHours == 0 &&
      !isHoliday &&
      leaveType == null &&
      missionId == null &&
      clockInMinutes == null &&
      clockOutMinutes == null &&
      shiftType == null &&
      intervals.isEmpty &&
      note.isEmpty;

  double get totalHours => regularHours + overtimeHours;

  WorkDay copyWith({
    int? id,
    DateTime? date,
    double? regularHours,
    int? overtimeMinutes,
    double? nightHours,
    bool? isHoliday,
    LeaveType? leaveType,
    int? missionId,
    String? note,
    int? clockInMinutes,
    int? clockOutMinutes,
    int? breakMinutes,
    ShiftType? shiftType,
    List<WorkInterval>? intervals,
    DateTime? updatedAt,
    bool clearLeaveType = false,
    bool clearMission = false,
    bool clearAttendance = false,
    bool clearBreak = false,
    bool clearShiftType = false,
  }) =>
      WorkDay(
        id: id ?? this.id,
        date: date ?? this.date,
        regularHours: regularHours ?? this.regularHours,
        overtimeMinutes: overtimeMinutes ?? this.overtimeMinutes,
        nightHours: nightHours ?? this.nightHours,
        isHoliday: isHoliday ?? this.isHoliday,
        leaveType: clearLeaveType ? null : (leaveType ?? this.leaveType),
        missionId: clearMission ? null : (missionId ?? this.missionId),
        note: note ?? this.note,
        clockInMinutes:
            clearAttendance ? null : (clockInMinutes ?? this.clockInMinutes),
        clockOutMinutes: clearAttendance
            ? null
            : (clockOutMinutes ?? this.clockOutMinutes),
        breakMinutes: clearBreak ? null : (breakMinutes ?? this.breakMinutes),
        shiftType:
            clearShiftType ? null : (shiftType ?? this.shiftType),
        intervals: intervals ?? this.intervals,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'date': dateKey(date),
        'regular_hours': regularHours,
        'overtime_minutes': overtimeMinutes,
        'night_hours': nightHours,
        'is_holiday': isHoliday ? 1 : 0,
        'leave_type': leaveType?.name,
        'mission_id': missionId,
        'note': note,
        'clock_in_minutes': clockInMinutes,
        'clock_out_minutes': clockOutMinutes,
        'break_minutes': breakMinutes,
        'shift_type': shiftType?.name,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory WorkDay.fromDbMap(Map<String, Object?> map) => WorkDay(
        id: map['id'] as int?,
        date: parseDateKey(map['date'] as String?) ?? DateTime(2000),
        regularHours: (map['regular_hours'] as num?)?.toDouble() ?? 0,
        overtimeMinutes: (map['overtime_minutes'] as num?)?.round() ?? 0,
        nightHours: (map['night_hours'] as num?)?.toDouble() ?? 0,
        isHoliday: (map['is_holiday'] as int? ?? 0) == 1,
        leaveType: leaveTypeFromName(map['leave_type'] as String?),
        missionId: map['mission_id'] as int?,
        note: (map['note'] as String?) ?? '',
        clockInMinutes: (map['clock_in_minutes'] as num?)?.toInt(),
        clockOutMinutes: (map['clock_out_minutes'] as num?)?.toInt(),
        breakMinutes: (map['break_minutes'] as num?)?.toInt(),
        shiftType: shiftTypeFromName(map['shift_type'] as String?),
        updatedAt: DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
            DateTime(2000),
      );
}
