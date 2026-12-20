import '../core/format.dart';

/// One clock-in / clock-out interval of a floating work day.
///
/// Minutes are from midnight (0..1439). An interval with `endMinutes <
/// startMinutes` runs past midnight (a night shift). Intervals are stored in
/// the `work_intervals` table, keyed by the same date key as `work_days`.
class WorkInterval {
  const WorkInterval({
    this.id,
    required this.workDate,
    required this.startMinutes,
    required this.endMinutes,
    required this.createdAt,
  });

  final int? id;
  final DateTime workDate;
  final int startMinutes;
  final int endMinutes;
  final DateTime createdAt;

  bool get isOvernight => endMinutes < startMinutes;

  bool get hasSameTime => startMinutes == endMinutes;

  /// Raw duration of this interval in minutes. An overnight interval adds a
  /// full day (1440 minutes).
  int get rawMinutes {
    final int raw = endMinutes - startMinutes;
    return raw < 0 ? raw + 1440 : raw;
  }

  WorkInterval copyWith({
    int? id,
    DateTime? workDate,
    int? startMinutes,
    int? endMinutes,
    DateTime? createdAt,
  }) =>
      WorkInterval(
        id: id ?? this.id,
        workDate: workDate ?? this.workDate,
        startMinutes: startMinutes ?? this.startMinutes,
        endMinutes: endMinutes ?? this.endMinutes,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'work_date': dateKey(workDate),
        'start_minutes': startMinutes,
        'end_minutes': endMinutes,
        'created_at': createdAt.toIso8601String(),
      };

  factory WorkInterval.fromDbMap(Map<String, Object?> map) => WorkInterval(
        id: map['id'] as int?,
        workDate: parseDateKey(map['work_date'] as String?) ?? DateTime(2000),
        startMinutes: (map['start_minutes'] as num?)?.round() ?? 0,
        endMinutes: (map['end_minutes'] as num?)?.round() ?? 0,
        createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ??
            DateTime(2000),
      );
}
