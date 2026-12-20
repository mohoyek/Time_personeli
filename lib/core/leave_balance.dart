import 'format.dart';

/// Default annual leave entitlement in days (Section 1 setting).
const int defaultAnnualLeaveDays = 26;

/// Largest annual leave entitlement the settings form accepts.
const int maxAnnualLeaveDays = 60;

/// Persian error for the annual leave days field, or null when it is valid.
///
/// The value must be a whole number greater than zero and not above
/// [maxAnnualLeaveDays].
String? annualLeaveDaysError(String text) {
  final num? parsed = parseNumber(text);
  if (parsed == null) {
    return 'سهمیه مرخصی سالانه را درست وارد کنید.';
  }
  if (parsed != parsed.roundToDouble()) {
    return 'سهمیه مرخصی سالانه باید عدد صحیح باشد.';
  }
  final int days = parsed.round();
  if (days <= 0) {
    return 'سهمیه مرخصی سالانه باید بیشتر از صفر باشد.';
  }
  if (days > maxAnnualLeaveDays) {
    return 'سهمیه مرخصی سالانه نباید بیشتر از ۶۰ روز باشد.';
  }
  return null;
}
