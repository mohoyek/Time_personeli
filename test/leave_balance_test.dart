import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/leave_balance.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/work_day.dart';

/// Section 4: leave balance mapping uses the existing LeaveType enum.
void main() {
  test('only entitled paid leave counts toward the annual balance', () {
    expect(leaveCountsTowardAnnualBalance(LeaveType.paid), isTrue);
    expect(leaveCountsTowardAnnualBalance(LeaveType.sick), isFalse);
    expect(leaveCountsTowardAnnualBalance(LeaveType.unpaid), isFalse);
    expect(leaveCountsTowardAnnualBalance(null), isFalse);
  });

  test('only unpaid leave reduces pay', () {
    expect(leaveReducesPay(LeaveType.unpaid), isTrue);
    expect(leaveReducesPay(LeaveType.paid), isFalse);
    expect(leaveReducesPay(LeaveType.sick), isFalse);
    expect(leaveReducesPay(null), isFalse);
  });

  test('sick and unpaid days are not included in used annual days', () {
    final List<LeaveType?> days = <LeaveType?>[
      LeaveType.paid,
      LeaveType.paid,
      LeaveType.sick,
      LeaveType.unpaid,
      null,
    ];
    expect(annualLeaveUsedDays(days), 2);
    final int entitlement = const AppSettings().annualLeaveDays;
    expect(entitlement, 26);
    expect(remainingAnnualLeaveDays(entitlement, annualLeaveUsedDays(days)),
        24);
  });

  test('remaining can be negative when used exceeds the entitlement', () {
    expect(remainingAnnualLeaveDays(26, 30), -4);
    expect(remainingAnnualLeaveDays(0, 1), -1);
  });
}
