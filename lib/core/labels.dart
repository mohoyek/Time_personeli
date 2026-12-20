import '../models/work_day.dart';

/// Persian month names, index 0 = فروردین.
const List<String> jalaliMonthNames = <String>[
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

/// Weekday names starting on Saturday (Persian week).
const List<String> jalaliWeekdayNames = <String>[
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه',
];

String leaveTypeLabel(LeaveType type) {
  switch (type) {
    case LeaveType.paid:
      return 'مرخصی با حقوق';
    case LeaveType.sick:
      return 'مرخصی استعلاجی';
    case LeaveType.unpaid:
      return 'مرخصی بدون حقوق';
  }
}

LeaveType? leaveTypeFromName(String? name) {
  if (name == null || name.isEmpty) return null;
  for (final LeaveType type in LeaveType.values) {
    if (type.name == name) return type;
  }
  return null;
}

String shiftTypeLabel(ShiftType? type) {
  switch (type ?? ShiftType.none) {
    case ShiftType.none:
      return 'بدون نوبت';
    case ShiftType.morning:
      return 'صبح‌کاری';
    case ShiftType.evening:
      return 'عصرکاری';
    case ShiftType.night:
      return 'شب‌کاری';
  }
}

ShiftType? shiftTypeFromName(String? name) {
  if (name == null || name.isEmpty || name == 'none') return null;
  for (final ShiftType type in ShiftType.values) {
    if (type != ShiftType.none && type.name == name) return type;
  }
  return null;
}
