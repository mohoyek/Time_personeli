import '../core/format.dart';
import '../core/labels.dart';

enum LeaveType { paid, sick, unpaid }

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
  final DateTime updatedAt;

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
    DateTime? updatedAt,
    bool clearLeaveType = false,
    bool clearMission = false,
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
        updatedAt: DateTime.tryParse((map['updated_at'] as String?) ?? '') ??
            DateTime(2000),
      );
}
