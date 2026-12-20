import '../models/work_day.dart';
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


/// Whether a leave type uses the annual entitlement.
///
/// Only entitled paid leave (`paid`) counts. Sick leave (`sick`) and unpaid
/// leave (`unpaid`) do not use the annual balance. Any other value has no
/// balance effect.
bool leaveCountsTowardAnnualBalance(LeaveType? type) => type == LeaveType.paid;

/// Whether a leave type reduces pay (unpaid leave).
bool leaveReducesPay(LeaveType? type) => type == LeaveType.unpaid;

/// Counts the days that use the annual leave entitlement.
int annualLeaveUsedDays(Iterable<LeaveType?> types) =>
    types.where(leaveCountsTowardAnnualBalance).length;

/// Remaining annual leave entitlement. Can be negative when used exceeds the
/// entitlement.
int remainingAnnualLeaveDays(int entitlementDays, int usedDays) =>
    entitlementDays - usedDays;
