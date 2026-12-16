import 'format.dart';

/// Normalises text for Persian-aware contains matching.
///
/// Arabic ي/ك are treated as Persian ی/ک, Persian/Arabic digits become latin
/// digits, ZWNJ is ignored, and Latin letters are case-insensitive.
String normaliseSearchText(String value) => toLatinDigits(value)
    .toLowerCase()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('\u200c', '')
    .replaceAll('\u200f', '')
    .replaceAll('\u200e', '')
    .replaceAll(RegExp(r'\s+'), '');

/// True when a day matches the typed search text.
///
/// Matches note text, mission destination, leave type label, the Jalali day
/// number, or the full Jalali date string. An empty query matches every day.
bool matchesDaySearch(
  String query, {
  required String note,
  required String destination,
  required String leaveLabel,
  required DateTime date,
  required int dayNumber,
}) {
  final String q = normaliseSearchText(query);
  if (q.isEmpty) return true;

  final String normalisedNote = normaliseSearchText(note);
  if (normalisedNote.contains(q)) return true;

  if (normaliseSearchText(destination).contains(q)) return true;

  if (normaliseSearchText(leaveLabel).contains(q)) return true;

  // Day number, with or without leading zeros (۵ or 05 or 5).
  final String dayLatin = toLatinDigits(q.replaceAll('۰', '0'));
  final int? typedDay = int.tryParse(dayLatin);
  if (typedDay != null && typedDay == dayNumber) return true;

  // Only Jalali date text is matched; the Gregorian storage key must not
  // match a Persian day number (for example 6 in 2025-11-26).
  final List<String> dateTexts = <String>[
    formatDate(date),
    formatDateLong(date),
  ];
  for (final String text in dateTexts) {
    if (normaliseSearchText(text).contains(q)) return true;
  }
  return false;
}
