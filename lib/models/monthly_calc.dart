import 'dart:convert';

import '../core/format.dart';
import 'law_parameters.dart';
import 'payroll_result.dart';

/// A saved monthly calculation.
///
/// It keeps the full rule snapshot ([parameters]) next to the numbers, so the
/// result can never change when the owner edits the rules later.
class MonthlyCalc {
  const MonthlyCalc({
    this.id,
    required this.monthKey,
    required this.monthStart,
    required this.lawVersionId,
    required this.lawVersionLabel,
    required this.parameters,
    required this.result,
    required this.computedAt,
  });

  final int? id;
  final String monthKey;
  final DateTime monthStart;
  final int lawVersionId;
  final String lawVersionLabel;
  final LawParameters parameters;
  final PayrollResult result;
  final DateTime computedAt;

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'month_key': monthKey,
        'month_start': dateKey(monthStart),
        'law_version_id': lawVersionId,
        'law_version_label': lawVersionLabel,
        'parameters': parameters.encode(),
        'result': result.encode(),
        'computed_at': computedAt.toIso8601String(),
      };

  factory MonthlyCalc.fromDbMap(Map<String, Object?> map) => MonthlyCalc(
        id: map['id'] as int?,
        monthKey: (map['month_key'] as String?) ?? '',
        monthStart: parseDateKey(map['month_start'] as String?) ?? DateTime(2000),
        lawVersionId: map['law_version_id'] as int? ?? 0,
        lawVersionLabel: (map['law_version_label'] as String?) ?? '',
        parameters: LawParameters.decode((map['parameters'] as String?) ?? '{}'),
        result: PayrollResult.fromJson(
            jsonDecode((map['result'] as String?) ?? '{}')
                as Map<String, dynamic>),
        computedAt:
            DateTime.tryParse((map['computed_at'] as String?) ?? '') ??
                DateTime(2000),
      );
}
