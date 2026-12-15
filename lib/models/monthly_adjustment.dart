/// Kind of a per-month custom entry.
enum AdjustmentKind { benefit, deduction }

/// A custom monthly benefit or deduction.
///
/// It belongs to one Jalali month (`year_month`, for example "1404-01") and is
/// copied into the month's payroll snapshot when the month is calculated, so
/// an old month keeps its own list even after the rows are edited or deleted.
///
/// * A **benefit** is added to gross. Insurance and tax follow [insurable] and
///   [taxable].
/// * A **deduction** is subtracted from net pay after tax. It is never part of
///   the insurance or tax base.
class MonthlyAdjustment {
  const MonthlyAdjustment({
    this.id,
    required this.yearMonth,
    required this.kind,
    required this.name,
    required this.amountRial,
    this.insurable = true,
    this.taxable = true,
    this.note = '',
    required this.createdAt,
  });

  final int? id;
  final String yearMonth;
  final AdjustmentKind kind;
  final String name;
  final int amountRial;

  /// Only meaningful for a benefit. A deduction is never insurable.
  final bool insurable;

  /// Only meaningful for a benefit. A deduction is never taxable.
  final bool taxable;
  final String note;

  /// Unix time in milliseconds.
  final int createdAt;

  bool get isBenefit => kind == AdjustmentKind.benefit;

  static AdjustmentKind kindFromName(String? value) =>
      value == AdjustmentKind.deduction.name
          ? AdjustmentKind.deduction
          : AdjustmentKind.benefit;

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'year_month': yearMonth,
        'kind': kind.name,
        'name': name,
        'amount': amountRial,
        'is_insurable': insurable ? 1 : 0,
        'is_taxable': taxable ? 1 : 0,
        'note': note,
        'created_at': createdAt,
      };

  factory MonthlyAdjustment.fromDbMap(Map<String, Object?> map) =>
      MonthlyAdjustment(
        id: map['id'] as int?,
        yearMonth: (map['year_month'] as String?) ?? '',
        kind: kindFromName(map['kind'] as String?),
        name: (map['name'] as String?) ?? '',
        amountRial: (map['amount'] as num?)?.round() ?? 0,
        insurable: ((map['is_insurable'] as num?)?.toInt() ?? 0) == 1,
        taxable: ((map['is_taxable'] as num?)?.toInt() ?? 0) == 1,
        note: (map['note'] as String?) ?? '',
        createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
      );

  /// Copy stored inside the monthly snapshot JSON.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'year_month': yearMonth,
        'kind': kind.name,
        'name': name,
        'amount': amountRial,
        'is_insurable': insurable,
        'is_taxable': taxable,
        'note': note,
        'created_at': createdAt,
      };

  factory MonthlyAdjustment.fromJson(Map<String, dynamic> json) =>
      MonthlyAdjustment(
        yearMonth: (json['year_month'] as String?) ?? '',
        kind: kindFromName(json['kind'] as String?),
        name: (json['name'] as String?) ?? '',
        amountRial: (json['amount'] as num?)?.round() ?? 0,
        insurable: (json['is_insurable'] as bool?) ?? true,
        taxable: (json['is_taxable'] as bool?) ?? true,
        note: (json['note'] as String?) ?? '',
        createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      );

  /// Tolerant parser for the snapshot array. A missing or bad array is an
  /// empty list, so old snapshots need no migration.
  static List<MonthlyAdjustment> listFromJson(dynamic raw) {
    if (raw is! List<dynamic>) return const <MonthlyAdjustment>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> entry) =>
            MonthlyAdjustment.fromJson(Map<String, dynamic>.from(entry)))
        .toList(growable: false);
  }
}
