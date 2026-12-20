import '../models/work_interval.dart';
import 'format.dart';

/// One editable interval row (start or end may still be empty).
class IntervalDraft {
  const IntervalDraft({this.startMinutes, this.endMinutes});

  final int? startMinutes;
  final int? endMinutes;

  bool get isEmpty => startMinutes == null && endMinutes == null;

  bool get isComplete => startMinutes != null && endMinutes != null;

  bool get isOvernight =>
      isComplete && endMinutes! < startMinutes!;

  int get rawMinutes {
    if (!isComplete || startMinutes == endMinutes) return 0;
    final int raw = endMinutes! - startMinutes!;
    return raw < 0 ? raw + 1440 : raw;
  }
}

/// Converts stored intervals to editable drafts.
List<IntervalDraft> intervalDraftsFromIntervals(
  List<WorkInterval> intervals,
) =>
    <IntervalDraft>[
      for (final WorkInterval interval in intervals)
        IntervalDraft(
          startMinutes: interval.startMinutes,
          endMinutes: interval.endMinutes,
        ),
    ];

List<List<int>> _segments(int start, int end) {
  if (end > start) {
    return <List<int>>[
      <int>[start, end],
    ];
  }
  final List<List<int>> result = <List<int>>[];
  if (start < 1440) result.add(<int>[start, 1440]);
  if (end > 0) result.add(<int>[0, end]);
  return result;
}

bool _overlaps(IntervalDraft a, IntervalDraft b) {
  final List<List<int>> segmentsA = _segments(a.startMinutes!, a.endMinutes!);
  final List<List<int>> segmentsB = _segments(b.startMinutes!, b.endMinutes!);
  for (final List<int> sa in segmentsA) {
    for (final List<int> sb in segmentsB) {
      if (sa[0] < sb[1] && sb[0] < sa[1]) return true;
    }
  }
  return false;
}

/// Persian validation message for a day's interval rows, or null when valid.
///
/// Rejects empty or incomplete rows, times outside 0..1439, start == end and
/// overlapping intervals (including overlaps across midnight). An overnight
/// interval (end < start) is allowed.
String? validateIntervalDrafts(List<IntervalDraft> drafts) {
  for (final IntervalDraft draft in drafts) {
    if (draft.isEmpty) {
      return 'بازه خالی است؛ ساعت شروع و پایان را وارد کنید یا بازه را حذف کنید.';
    }
  }
  for (final IntervalDraft draft in drafts) {
    if (!draft.isComplete) {
      return 'ساعت شروع و پایان هر بازه را کامل وارد کنید.';
    }
    final int start = draft.startMinutes!;
    final int end = draft.endMinutes!;
    if (start < 0 || start > 1439 || end < 0 || end > 1439) {
      return 'ساعت بازه باید بین ۰۰:۰۰ و ۲۳:۵۹ باشد.';
    }
    if (start == end) {
      return 'ساعت شروع و پایان یک بازه نباید یکی باشد.';
    }
  }
  for (int i = 0; i < drafts.length; i++) {
    for (int j = i + 1; j < drafts.length; j++) {
      if (_overlaps(drafts[i], drafts[j])) {
        return 'بازه‌های زمانی این روز با هم هم‌پوشانی دارند.';
      }
    }
  }
  return null;
}

/// Same validation for stored intervals.
String? validateIntervals(List<WorkInterval> intervals) =>
    validateIntervalDrafts(intervalDraftsFromIntervals(intervals));

/// Sum of raw interval durations minus the day-level break, never below 0.
int totalWorkedMinutes(
  List<WorkInterval> intervals, {
  required int breakMinutes,
}) {
  int raw = 0;
  for (final WorkInterval interval in intervals) {
    raw += interval.rawMinutes;
  }
  final int worked = raw - (breakMinutes < 0 ? 0 : breakMinutes);
  return worked < 0 ? 0 : worked;
}

/// Live preview total of editable drafts. Incomplete or equal-time rows add
/// nothing.
int totalDraftWorkedMinutes(
  List<IntervalDraft> drafts, {
  required int breakMinutes,
}) {
  int raw = 0;
  for (final IntervalDraft draft in drafts) {
    raw += draft.rawMinutes;
  }
  final int worked = raw - (breakMinutes < 0 ? 0 : breakMinutes);
  return worked < 0 ? 0 : worked;
}

bool hasOvernightDraft(List<IntervalDraft> drafts) =>
    drafts.any((IntervalDraft draft) => draft.isOvernight);

bool hasOvernightIntervals(List<WorkInterval> intervals) =>
    intervals.any((WorkInterval interval) => interval.isOvernight);

/// Compact clock range, for example «۰۸:۰۰-۱۲:۰۰».
String formatIntervalRange(int startMinutes, int endMinutes) =>
    '${formatClockMinutes(startMinutes)}-${formatClockMinutes(endMinutes)}';

/// Compact joined ranges for tables and reports.
String formatIntervalsCompact(List<WorkInterval> intervals) => intervals
    .map((WorkInterval interval) =>
        formatIntervalRange(interval.startMinutes, interval.endMinutes))
    .join('، ');
