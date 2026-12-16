import '../models/jalali_month.dart';

/// The settings key that stores the last opened month (for example `1404-09`).
const String lastOpenedMonthKey = 'last_opened_year_month';

/// Restores a month from a stored settings value. Missing or invalid values
/// fall back to [fallback] (normally the current Jalali month).
JalaliMonth monthFromSetting(String? value, {required JalaliMonth fallback}) {
  return JalaliMonth.tryParse(value) ?? fallback;
}

/// Next/previous month helpers shared by the buttons and arrow shortcuts.
JalaliMonth moveMonthBy(JalaliMonth month, int delta) => month.addMonths(delta);
