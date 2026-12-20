import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/core/work_intervals.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/mission.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/models/work_interval.dart';
import 'package:time_personeli/services/excel_export_service.dart';
import 'package:time_personeli/services/payroll_service.dart';
import 'package:time_personeli/services/pdf_templates.dart';

/// Section 8: PDF/Excel attendance intervals and unpaid line in payslip.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final JalaliMonth month = JalaliMonth(1404, 9);
  final List<DateTime> days = month.days;

  WorkInterval interval(DateTime date, int start, int end) => WorkInterval(
        workDate: date,
        startMinutes: start,
        endMinutes: end,
        createdAt: DateTime(2025, 1, 1),
      );

  LawParameters parameters() => LawParameters.initial().copyWith(
        baseMonthlySalaryRial: 120000000,
        housingAllowanceRial: 9000000,
        foodAllowanceRial: 22000000,
        dailyDivisor: 30,
        standardDailyHours: 8,
        overtimeMultiplier: 1.4,
        nightShiftExtraRate: 0.35,
        holidayExtraRate: 0.4,
        employeeInsuranceRate: 0.07,
        employerInsuranceRate: 0.23,
        insuranceCeilingRial: 0,
        taxExemptionMonthlyRial: 0,
        seniorityAnnualRate: 0,
        seniorityYears: 0,
        missionAllowancePerDayRial: 3000000,
        taxBrackets: const <TaxBracket>[
          TaxBracket(upToRial: null, rate: 0.10),
        ],
      );

  PdfReportData reportData(List<WorkDay> workDays) {
    final LawParameters params = parameters();
    final PayrollResult result = const PayrollService().calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'قانون آزمایشی',
      workDays: workDays,
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
      dailyRequiredMinutes: 480,
      monthlyRequiredMinutes: 10560,
      workingDaysCount: 22,
    );
    return PdfReportData(
      settings: const AppSettings(defaultBreakMinutes: 30),
      month: month,
      parameters: params,
      result: result,
      workDays: workDays,
      missions: const <Mission>[],
    );
  }

  test('attendance PDF content shows compact intervals and worked total',
      () {
    final DateTime date = days[1];
    final List<WorkInterval> intervals = <WorkInterval>[
      interval(date, 8 * 60, 12 * 60),
      interval(date, 13 * 60, 17 * 60),
    ];
    final WorkDay floating = WorkDay(
      date: date,
      breakMinutes: 30,
      intervals: intervals,
      updatedAt: DateTime(2025, 1, 1),
    );
    final AttendanceReportContent content =
        buildAttendanceReportContent(reportData(<WorkDay>[floating]));

    // Existing column order is preserved; new columns are appended.
    expect(content.dailyHeaders, hasLength(10));
    expect(content.dailyHeaders[7], 'ماموریت/یادداشت');
    expect(content.dailyHeaders[8], 'بازه‌ها');
    expect(content.dailyHeaders[9], 'جمع کارکرد');
    final List<String> row = content.dailyRows.single;
    expect(row[8], formatIntervalsCompact(intervals));
    // 4h + 4h = 8h raw, minus 30m break = 7h30m = 450 minutes.
    expect(row[9], formatMinutesCompact(450));
    expect(content.totalsLine, contains(formatMinutesCompact(450)));

    // Legacy clock rows (not yet migrated) still show a compact range.
    final WorkDay legacy = WorkDay(
      date: days[2],
      clockInMinutes: 8 * 60,
      clockOutMinutes: 16 * 60,
      updatedAt: DateTime(2025, 1, 1),
    );
    final AttendanceReportContent legacyContent =
        buildAttendanceReportContent(reportData(<WorkDay>[legacy]));
    expect(
      legacyContent.dailyRows.single[8],
      formatIntervalRange(8 * 60, 16 * 60),
    );
    // 8h minus default 30m break = 450 minutes.
    expect(legacyContent.dailyRows.single[9], formatMinutesCompact(450));
  });

  test('payslip PDF shows unpaid leave deduction line with days', () {
    final WorkDay unpaid = WorkDay(
      date: days[1],
      leaveType: LeaveType.unpaid,
      updatedAt: DateTime(2025, 1, 1),
    );
    final PdfReportData data = reportData(<WorkDay>[unpaid]);
    final PayslipReportContent content = buildPayslipReportContent(data);

    expect(data.result.unpaidLeaveDays, 1);
    expect(data.result.unpaidLeaveDeductionRial, 4000000);
    final List<PayrollLine> lines = content.deductions.lines;
    final PayrollLine unpaidLine = lines.firstWhere(
      (PayrollLine line) => line.key == 'unpaidLeave',
    );
    expect(unpaidLine.label, 'کسور مرخصی بدون حقوق (۱ روز)');
    expect(unpaidLine.amountRial, 4000000);

    final int linesSum = lines.fold<int>(
      0,
      (int sum, PayrollLine line) => sum + line.amountRial,
    );
    expect(linesSum, content.deductions.totalRial);
    expect(
      content.netPayRial,
      content.earnings.totalRial - content.deductions.totalRial,
    );
  });

  test('Excel workbook still builds with intervals and unpaid leave', () {
    final DateTime date = days[1];
    final List<WorkInterval> intervals = <WorkInterval>[
      interval(date, 8 * 60, 12 * 60),
      interval(date, 13 * 60, 17 * 60),
    ];
    final WorkDay floating = WorkDay(
      date: date,
      breakMinutes: 30,
      intervals: intervals,
      updatedAt: DateTime(2025, 1, 1),
    );
    final WorkDay unpaid = WorkDay(
      date: days[2],
      leaveType: LeaveType.unpaid,
      updatedAt: DateTime(2025, 1, 1),
    );
    final PdfReportData data = reportData(<WorkDay>[floating, unpaid]);
    final Uint8List bytes =
        const ExcelExportService().buildMonthlyWorkbook(
      settings: const AppSettings(defaultBreakMinutes: 30),
      month: month,
      workDays: <WorkDay>[floating, unpaid],
      missions: const <Mission>[],
      result: data.result,
      ruleLabel: 'قانون آزمایشی',
    );
    expect(bytes.length, greaterThan(1000));
    // XLSX is a ZIP archive.
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
  });
}
