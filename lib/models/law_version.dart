import 'dart:convert';

import '../core/format.dart';
import 'law_parameters.dart';

/// A version of the payroll rules.
///
/// Versions are immutable once saved: editing a rule inserts a new row, so
/// old monthly calculations keep their original numbers.
class LawVersion {
  const LawVersion({
    this.id,
    required this.label,
    required this.effectiveFrom,
    required this.parameters,
    this.note = '',
    required this.createdAt,
  });

  final int? id;
  final String label;

  /// Gregorian date on which this version starts to apply.
  final DateTime effectiveFrom;
  final LawParameters parameters;
  final String note;
  final DateTime createdAt;

  String get effectiveFromLabel => formatDateLong(effectiveFrom);

  LawVersion copyWith({
    int? id,
    String? label,
    DateTime? effectiveFrom,
    LawParameters? parameters,
    String? note,
    DateTime? createdAt,
  }) =>
      LawVersion(
        id: id ?? this.id,
        label: label ?? this.label,
        effectiveFrom: effectiveFrom ?? this.effectiveFrom,
        parameters: parameters ?? this.parameters,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'label': label,
        'effective_from': dateKey(effectiveFrom),
        'parameters': parameters.encode(),
        'note': note,
        'created_at': createdAt.toIso8601String(),
      };

  factory LawVersion.fromDbMap(Map<String, Object?> map) => LawVersion(
        id: map['id'] as int?,
        label: (map['label'] as String?) ?? '',
        effectiveFrom:
            parseDateKey(map['effective_from'] as String?) ?? DateTime(2000),
        parameters: LawParameters.decode(
            (map['parameters'] as String?) ?? jsonEncode(const <String, Object>{})),
        note: (map['note'] as String?) ?? '',
        createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ??
            DateTime(2000),
      );
}
