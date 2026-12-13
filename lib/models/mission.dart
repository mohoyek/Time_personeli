import '../core/format.dart';

/// A work mission (mamooriyat) with an optional per-day allowance.
///
/// `allowancePerDayRial == null` means "use the active rule parameter".
class Mission {
  const Mission({
    this.id,
    required this.startDate,
    required this.endDate,
    required this.destination,
    this.allowancePerDayRial,
    this.note = '',
    required this.createdAt,
  });

  final int? id;
  final DateTime startDate;
  final DateTime endDate;
  final String destination;
  final int? allowancePerDayRial;
  final String note;
  final DateTime createdAt;

  /// Inclusive day count, never negative.
  int get days {
    final int diff = endDate.difference(startDate).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  String get rangeLabel => '${formatDate(startDate)} تا ${formatDate(endDate)}';

  /// Number of days of this mission that fall inside [from]..[to].
  int daysWithin(DateTime from, DateTime to) {
    DateTime start = startDate.isAfter(from) ? startDate : from;
    DateTime end = endDate.isBefore(to) ? endDate : to;
    start = DateTime(start.year, start.month, start.day);
    end = DateTime(end.year, end.month, end.day);
    final int diff = end.difference(start).inDays + 1;
    return diff < 0 ? 0 : diff;
  }

  bool covers(DateTime date) {
    final DateTime day = DateTime(date.year, date.month, date.day);
    final DateTime start = DateTime(startDate.year, startDate.month, startDate.day);
    final DateTime end = DateTime(endDate.year, endDate.month, endDate.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  Mission copyWith({
    int? id,
    DateTime? startDate,
    DateTime? endDate,
    String? destination,
    int? allowancePerDayRial,
    String? note,
    DateTime? createdAt,
  }) =>
      Mission(
        id: id ?? this.id,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        destination: destination ?? this.destination,
        allowancePerDayRial: allowancePerDayRial ?? this.allowancePerDayRial,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'start_date': dateKey(startDate),
        'end_date': dateKey(endDate),
        'destination': destination,
        'days': days,
        'allowance_per_day_rial': allowancePerDayRial,
        'note': note,
        'created_at': createdAt.toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

  factory Mission.fromDbMap(Map<String, Object?> map) => Mission(
        id: map['id'] as int?,
        startDate: parseDateKey(map['start_date'] as String?) ?? DateTime(2000),
        endDate: parseDateKey(map['end_date'] as String?) ?? DateTime(2000),
        destination: (map['destination'] as String?) ?? '',
        allowancePerDayRial: map['allowance_per_day_rial'] as int?,
        note: (map['note'] as String?) ?? '',
        createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ??
            DateTime(2000),
      );
}
