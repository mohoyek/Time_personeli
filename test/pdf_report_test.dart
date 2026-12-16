import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/models/app_settings.dart';
import 'package:time_personeli/models/jalali_month.dart';
import 'package:time_personeli/models/law_parameters.dart';
import 'package:time_personeli/models/mission.dart';
import 'package:time_personeli/models/monthly_adjustment.dart';
import 'package:time_personeli/models/payroll_result.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/services/payroll_service.dart';
import 'package:time_personeli/services/pdf_report_service.dart';
import 'package:time_personeli/services/pdf_templates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final JalaliMonth month = JalaliMonth(1404, 9);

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
          TaxBracket(upToRial: 100000000, rate: 0.10),
          TaxBracket(upToRial: null, rate: 0.20),
        ],
      );

  PdfReportData data({
    List<MonthlyAdjustment> adjustments = const <MonthlyAdjustment>[],
    bool mission = false,
    String overtimeMode = 'law',
  }) {
    final List<DateTime> days = month.days;
    final LawParameters params = parameters().copyWith(
      marriageAllowanceRial: 10000000,
      fixedBenefit1Name: 'حق مسکن ویژه',
      fixedBenefit1AmountRial: 15000000,
    );
    final List<Mission> missions = <Mission>[
      if (mission)
        Mission(
          startDate: days[5],
          endDate: days[5],
          destination: 'شیراز',
          createdAt: DateTime(2025, 1, 1),
        ),
    ];
    final List<WorkDay> workDays = <WorkDay>[
      WorkDay(
        date: days[1],
        regularHours: 8,
        overtimeMinutes: 120,
        nightHours: 2,
        updatedAt: DateTime(2025, 1, 1),
      ),
      WorkDay(
        date: days[2],
        regularHours: 8,
        note: 'پروژه ویژه',
        updatedAt: DateTime(2025, 1, 1),
      ),
      WorkDay(
        date: days[3],
        leaveType: LeaveType.paid,
        updatedAt: DateTime(2025, 1, 1),
      ),
      WorkDay(
        date: days[4],
        regularHours: 8,
        isHoliday: true,
        updatedAt: DateTime(2025, 1, 1),
      ),
    ];
    final PayrollResult result = const PayrollService().calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'قانون آزمایشی',
      workDays: workDays,
      missions: missions,
      computedAt: DateTime(2025, 1, 1),
      overtimeMode: overtimeMode,
      fixedOvertimeHourlyRate: 100000,
      isMarried: true,
      adjustments: adjustments,
    );
    return PdfReportData(
      settings: const AppSettings(
        fullName: 'علی رضایی',
        jobTitle: 'کارشناس',
        workplace: 'شرکت نمونه',
        personnelCode: '12345',
        insuranceNumber: '67890',
      ),
      month: month,
      parameters: params,
      result: result,
      workDays: workDays,
      missions: missions,
    );
  }

  test('template registry exposes the attendance report and payslip', () {
    expect(PdfReportService.templates.keys,
        containsAll(<String>['attendance_report', 'payslip']));
    expect(const AttendanceReportTemplate().id, 'attendance_report');
    expect(const AttendanceReportTemplate().title, 'گزارش کارکرد');
    expect(const PayslipTemplate().id, 'payslip');
    expect(const PayslipTemplate().title, 'فیش حقوقی');
    expect(const PdfReportService().template('payslip').id, 'payslip');
    expect(const PdfReportService().template('attendance_report').id,
        'attendance_report');
  });

  test('attendance report content has no monetary strings or amounts', () {
    final PdfReportData reportData = data(mission: true);
    final AttendanceReportContent content =
        buildAttendanceReportContent(reportData);

    expect(content.header.title, 'گزارش کارکرد');
    expect(content.header.personName, 'علی رضایی');
    expect(content.header.jobTitle, 'کارشناس');
    expect(content.header.company, 'شرکت نمونه');
    expect(content.header.monthLabel, month.label);
    expect(content.header.generatedOn, isNotEmpty);
    expect(
      content.summary.map((PdfSummaryItem item) => item.label).toList(),
      <String>['روز کارکرد', 'ساعت عادی', 'اضافه‌کاری', 'شب‌کاری', 'ماموریت'],
    );
    expect(content.dailyHeaders, contains('ماموریت/یادداشت'));
    expect(content.dailyRows, hasLength(4));
    expect(content.dailyRows[0][7], '-');
    expect(content.dailyRows[1][7], 'پروژه ویژه');
    expect(content.dailyRows[3][5], 'بله');
    expect(content.totalsLine, contains('ساعت عادی'));
    expect(content.totalsLine, isNot(contains('ریال')));

    final List<String> texts = content.allTexts.toList();
    for (final String forbidden in <String>[
      'ریال',
      'تومان',
      'حقوق و مزایا',
      'حقوق پایه',
      'جمع حقوق',
      'خالص پرداختی',
      'مزایا',
      'کسورات',
      'بیمه',
      'مالیات',
      'پاداش',
      'وام',
    ]) {
      expect(
        texts.any((String text) => text.contains(forbidden)),
        isFalse,
        reason: 'attendance report must not contain "$forbidden"',
      );
    }
    final PayrollResult result = reportData.result;
    expect(texts, isNot(contains(formatNumber(result.grossEarningsRial))));
    expect(texts, isNot(contains(formatNumber(result.netPayRial))));
    expect(texts, isNot(contains(formatNumber(result.baseSalaryRial))));
    expect(
      texts.any((String text) => text.contains('اضافه‌کاری')),
      isTrue,
    );
    expect(
      texts.any((String text) => text.contains('شب‌کاری')),
      isTrue,
    );
  });

  test('payslip content uses the new title, overtime mode and net pay', () {
    final PdfReportData reportData = data(
      mission: true,
      overtimeMode: 'fixed_hourly',
      adjustments: <MonthlyAdjustment>[
        MonthlyAdjustment(
          yearMonth: month.key,
          kind: AdjustmentKind.benefit,
          name: 'پاداش',
          amountRial: 5000000,
          insurable: true,
          taxable: true,
          createdAt: 0,
        ),
        MonthlyAdjustment(
          yearMonth: month.key,
          kind: AdjustmentKind.deduction,
          name: 'وام',
          amountRial: 2000000,
          insurable: false,
          taxable: false,
          createdAt: 0,
        ),
      ],
    );
    final PayslipReportContent content = buildPayslipReportContent(reportData);

    expect(content.header.title, 'فیش حقوقی');
    expect(content.header.personName, 'علی رضایی');
    expect(content.header.company, 'شرکت نمونه');
    expect(content.overtimeModeLine, contains('ثابت ساعتی'));
    expect(content.summary.map((PdfSummaryItem item) => item.label).toList(),
        <String>['روز کارکرد', 'ساعت عادی', 'اضافه‌کاری', 'شب‌کاری', 'ماموریت']);
    expect(content.identityLine, contains('کد پرسنلی: 12345'));
    expect(content.identityLine, contains('شماره بیمه: 67890'));
    expect(content.footerNote, contains('قانون آزمایشی'));
    expect(content.netPayRial, reportData.result.netPayRial);
    expect(content.earnings.title, 'حقوق و مزایا');
    expect(content.deductions.title, 'کسورات');
  });

  test('payslip merges month benefits and deductions into the main tables',
      () {
    final PdfReportData reportData = data(
      mission: true,
      overtimeMode: 'fixed_hourly',
      adjustments: <MonthlyAdjustment>[
        MonthlyAdjustment(
          yearMonth: month.key,
          kind: AdjustmentKind.benefit,
          name: 'پاداش',
          amountRial: 5000000,
          insurable: true,
          taxable: true,
          createdAt: 0,
        ),
        MonthlyAdjustment(
          yearMonth: month.key,
          kind: AdjustmentKind.deduction,
          name: 'وام',
          amountRial: 2000000,
          insurable: false,
          taxable: false,
          createdAt: 0,
        ),
      ],
    );
    final PayslipReportContent content = buildPayslipReportContent(reportData);
    final PayrollResult result = reportData.result;
    final List<String> earningLabels =
        content.earnings.lines.map((PayrollLine line) => line.label).toList();
    final List<String> deductionLabels =
        content.deductions.lines.map((PayrollLine line) => line.label).toList();

    // Every component has its own row, including marriage, fixed benefits,
    // custom benefits, overtime, mission, insurance, tax and custom deductions.
    expect(earningLabels, contains('حق تاهل'));
    expect(earningLabels, contains('حق مسکن ویژه'));
    expect(earningLabels, contains('پاداش'));
    expect(earningLabels, contains('اضافه‌کاری'));
    expect(earningLabels, contains('کمک‌هزینه ماموریت'));
    expect(deductionLabels, contains('بیمه تامین اجتماعی (سهم کارگر)'));
    expect(deductionLabels, contains('مالیات بر درآمد'));
    expect(deductionLabels, contains('وام'));

    // Displayed rows sum exactly to the displayed totals.
    final int earningsSum = content.earnings.lines.fold<int>(
        0, (int sum, PayrollLine line) => sum + line.amountRial);
    final int deductionsSum = content.deductions.lines.fold<int>(
        0, (int sum, PayrollLine line) => sum + line.amountRial);
    expect(earningsSum, content.earnings.totalRial);
    expect(earningsSum, result.grossEarningsRial);
    expect(deductionsSum, content.deductions.totalRial);
    expect(deductionsSum, result.totalDeductionsRial);
    expect(result.earningLinesTotalRial, result.grossEarningsRial);
    expect(result.deductionLinesTotalRial, result.totalDeductionsRial);

    // Net pay is exactly gross minus deductions to the rial.
    expect(
      content.netPayRial,
      content.earnings.totalRial - content.deductions.totalRial,
    );
    expect(result.netPayRial,
        result.grossEarningsRial - result.totalDeductionsRial);
  });

  test('PDF service generates both report types with the Vazirmatn font',
      () async {
    final PdfReportData reportData = data(
      mission: true,
      overtimeMode: 'fixed_hourly',
      adjustments: <MonthlyAdjustment>[
        MonthlyAdjustment(
          yearMonth: month.key,
          kind: AdjustmentKind.benefit,
          name: 'پاداش',
          amountRial: 5000000,
          insurable: true,
          taxable: true,
          createdAt: 0,
        ),
        MonthlyAdjustment(
          yearMonth: month.key,
          kind: AdjustmentKind.deduction,
          name: 'وام',
          amountRial: 2000000,
          insurable: false,
          taxable: false,
          createdAt: 0,
        ),
      ],
    );
    const PdfReportService service = PdfReportService();
    final Uint8List attendance =
        await service.renderAttendanceReport(reportData);
    final Uint8List payslip = await service.renderPayslip(reportData);

    expect(attendance.length, greaterThan(1000));
    expect(payslip.length, greaterThan(1000));
    expect(String.fromCharCodes(attendance.take(5)), '%PDF-');
    expect(String.fromCharCodes(payslip.take(5)), '%PDF-');
    expect(attendance, isNot(equals(payslip)));
  });
}
