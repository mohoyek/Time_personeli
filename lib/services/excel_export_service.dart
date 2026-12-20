import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../core/format.dart';
import '../models/app_settings.dart';
import '../models/jalali_month.dart';
import '../models/mission.dart';
import '../models/monthly_adjustment.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import '../core/labels.dart';
import '../core/work_intervals.dart';
import 'attendance_service.dart';

/// Builds the monthly workbook.
///
/// Sheet 1 `کارکرد روزانه`: one row per day with real numeric hours.
/// Sheet 2 `خلاصه ماه`: payroll breakdown with real numeric amounts.
///
/// Numbers are written with [IntCellValue]/[DoubleCellValue] so Excel can sum
/// them; text cells hold Jalali dates and labels only.
class ExcelExportService {
  const ExcelExportService();

  Uint8List buildMonthlyWorkbook({
    required AppSettings settings,
    required JalaliMonth month,
    required List<WorkDay> workDays,
    required List<Mission> missions,
    required PayrollResult? result,
    required String ruleLabel,
  }) {
    final Excel excel = Excel.createExcel();
    excel.rename('Sheet1', 'کارکرد روزانه');
    final Sheet daily = excel['کارکرد روزانه'];
    daily.isRTL = true;

    daily.appendRow(<CellValue>[
      TextCellValue('تاریخ'),
      TextCellValue('روز'),
      TextCellValue('ورود'),
      TextCellValue('خروج'),
      TextCellValue('ساعت عادی'),
      TextCellValue('اضافه‌کاری (دقیقه)'),
      TextCellValue('اضافه‌کاری (ساعت:دقیقه)'),
      TextCellValue('شب‌کاری'),
      TextCellValue('تعطیل'),
      TextCellValue('مرخصی'),
      TextCellValue('ماموریت'),
      TextCellValue('توضیح'),
      TextCellValue('بازه‌ها'),
      TextCellValue('جمع کارکرد (دقیقه)'),
      TextCellValue('نوبت‌کاری'),
    ]);

    final List<WorkDay> sorted = List<WorkDay>.from(workDays)
      ..sort((WorkDay a, WorkDay b) => a.date.compareTo(b.date));

    double regularTotal = 0;
    int overtimeTotal = 0;
    double nightTotal = 0;
    int workedTotalMinutes = 0;

    for (final WorkDay day in sorted) {
      if (month.contains(day.date) == false) continue;
      final Mission? mission = _missionFor(day.date, missions);
      regularTotal += day.regularHours;
      overtimeTotal += day.overtimeMinutes;
      nightTotal += day.nightHours;
      final AttendanceDay? times = day.attendance(
        fallbackBreakMinutes: settings.defaultBreakMinutes,
      );
      // For floating rows this is the interval sum minus the day-level break.
      final int workedMinutes = day.displayWorkedMinutes(
        fallbackBreakMinutes: settings.defaultBreakMinutes,
      );
      workedTotalMinutes += workedMinutes;
      final String intervalsText = day.intervals.isNotEmpty
          ? formatIntervalsCompact(day.intervals)
          : (day.clockInMinutes != null && day.clockOutMinutes != null
              ? formatIntervalRange(
                  day.clockInMinutes!,
                  day.clockOutMinutes!,
                )
              : '');
      daily.appendRow(<CellValue>[
        TextCellValue(formatDate(day.date)),
        TextCellValue(formatWeekday(day.date)),
        TextCellValue(
          times == null ? '' : formatClockMinutes(times.clockInMinutes),
        ),
        TextCellValue(
          times == null ? '' : formatClockMinutes(times.clockOutMinutes),
        ),
        DoubleCellValue(day.regularHours),
        IntCellValue(day.overtimeMinutes),
        TextCellValue(
          day.overtimeMinutes == 0
              ? ''
              : formatMinutesCompact(day.overtimeMinutes),
        ),
        DoubleCellValue(day.nightHours),
        TextCellValue(day.isHoliday ? 'بله' : ''),
        TextCellValue(day.leaveType == null ? '' : leaveTypeLabel(day.leaveType!)),
        TextCellValue(mission?.destination ?? ''),
        TextCellValue(day.note),
        TextCellValue(intervalsText),
        IntCellValue(workedMinutes),
        TextCellValue(
          day.shiftType == null ? '' : shiftTypeLabel(day.shiftType),
        ),
      ]);
    }

    // Totals are real numbers too, so a user can extend the sheet safely.
    daily.appendRow(<CellValue>[
      TextCellValue('جمع'),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      DoubleCellValue(regularTotal),
      IntCellValue(overtimeTotal),
      TextCellValue(''),
      DoubleCellValue(nightTotal),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      TextCellValue(''),
      IntCellValue(workedTotalMinutes),
      TextCellValue(''),
    ]);

    final Sheet summary = excel['خلاصه ماه'];
    summary.isRTL = true;
    final CellStyle rightStyle =
        CellStyle(horizontalAlign: HorizontalAlign.Right);
    summary.appendRow(<CellValue>[
      TextCellValue('شرح'),
      TextCellValue('مقدار'),
    ]);
    // Row 0 is the header; each helper appends the next row.
    int summaryRow = 1;

    void text(String label, String value) {
      summary.appendRow(<CellValue>[
        TextCellValue(label),
        TextCellValue(value),
      ]);
      summaryRow += 1;
    }

    void money(String label, int? value) {
      summary.appendRow(<CellValue>[
        TextCellValue(label),
        if (value == null) TextCellValue('') else IntCellValue(value),
      ]);
      // Numeric value cell is right-aligned.
      summary
          .cell(CellIndex.indexByColumnRow(
              columnIndex: 1, rowIndex: summaryRow))
          .cellStyle = rightStyle;
      summaryRow += 1;
    }

    void number(String label, double? value) {
      summary.appendRow(<CellValue>[
        TextCellValue(label),
        if (value == null) TextCellValue('') else DoubleCellValue(value),
      ]);
      summary
          .cell(CellIndex.indexByColumnRow(
              columnIndex: 1, rowIndex: summaryRow))
          .cellStyle = rightStyle;
      summaryRow += 1;
    }

    text('نام', settings.fullName);
    text('عنوان شغلی', settings.jobTitle);
    text('محل کار', settings.workplace);
    text('ماه', month.label);
    text('نسخه قوانین', ruleLabel);
    text('تاریخ تهیه', formatDateTime(DateTime.now()));

    number('ساعت کار عادی', result?.regularHours ?? regularTotal);
    number('دقیقه اضافه‌کاری',
        (result?.overtimeMinutes ?? overtimeTotal).toDouble());
    text(
      'اضافه‌کاری (ساعت و دقیقه)',
      formatMinutes(result?.overtimeMinutes ?? overtimeTotal),
    );
    number('دقیقه اضافه‌کاری مبنای روزانه',
        (result?.dailyBasisOvertimeMinutes ?? overtimeTotal).toDouble());
    number('دقیقه اضافه‌کاری مبنای ماهانه',
        (result?.monthlyBasisOvertimeMinutes ?? overtimeTotal).toDouble());
    text(
      'مبنای اضافه‌کاری در این محاسبه',
      result?.overtimeBasis == 'monthly' ? 'ماهانه' : 'روزانه',
    );
    text(
      'نحوه محاسبه اضافه‌کاری',
      overtimeModeLabel(result?.overtimeMode),
    );
    number('ساعت شب‌کاری', result?.nightHours ?? nightTotal);
    number('روزهای ماموریت', (result?.missionDays ?? 0).toDouble());
    number('روزهای مرخصی با حقوق',
        (result?.paidLeaveDays ?? 0).toDouble());
    number('روزهای مرخصی بدون حقوق',
        (result?.unpaidLeaveDays ?? 0).toDouble());

    money('حقوق پایه', result?.baseSalaryRial);
    money('پایه سنوات', result?.seniorityPayRial);
    money('حق مسکن', result?.housingAllowanceRial);
    money('بن خواربار', result?.foodAllowanceRial);
    if ((result?.marriageAllowanceRial ?? 0) > 0) {
      money('حق تاهل', result?.marriageAllowanceRial);
    }
    for (final PayrollLine benefit
        in result?.fixedBenefits ?? const <PayrollLine>[]) {
      money(benefit.label, benefit.amountRial);
    }
    for (final MonthlyAdjustment entry
        in result?.adjustments ?? const <MonthlyAdjustment>[]) {
      final String name = entry.name.trim();
      if (entry.kind != AdjustmentKind.benefit ||
          name.isEmpty ||
          entry.amountRial <= 0) {
        continue;
      }
      money(name, entry.amountRial);
    }
    money('اضافه‌کاری', result?.overtimePayRial);
    money('شب‌کاری', result?.nightShiftPayRial);
    if ((result?.shiftWorkEnabled ?? false) ||
        (result?.shiftWorkPayRial ?? 0) > 0) {
      number('ساعت نوبت‌کاری', result?.shiftWorkHours ?? 0);
      money('نوبت‌کاری', result?.shiftWorkPayRial);
    }
    money('فوق‌العاده تعطیل', result?.holidayPayRial);
    money('ماموریت', result?.missionPayRial);
    money('جمع حقوق و مزایا', result?.grossEarningsRial);
    money('بیمه سهم کارگر', result?.insuranceEmployeeRial);
    money('مالیات', result?.taxRial);
    if ((result?.unpaidLeaveDeductionRial ?? 0) > 0) {
      final int unpaidDays = result?.unpaidLeaveDays ?? 0;
      money(
        unpaidDays > 0
            ? 'کسور مرخصی بدون حقوق (${toPersianDigits(unpaidDays)} روز)'
            : 'کسر مرخصی بدون حقوق',
        result?.unpaidLeaveDeductionRial,
      );
    }
    for (final MonthlyAdjustment entry
        in result?.adjustments ?? const <MonthlyAdjustment>[]) {
      final String name = entry.name.trim();
      if (entry.kind != AdjustmentKind.deduction ||
          name.isEmpty ||
          entry.amountRial <= 0) {
        continue;
      }
      money(name, entry.amountRial);
    }
    money('جمع کسورات', result?.totalDeductionsRial);
    money('خالص پرداختی', result?.netPayRial);
    money('بیمه سهم کارفرما (اطلاعی)', result?.insuranceEmployerRial);

    // Custom monthly adjustments get their own sheet when any entry exists.
    final List<MonthlyAdjustment> adjustments =
        result?.adjustments ?? const <MonthlyAdjustment>[];
    if (adjustments.isNotEmpty) {
      final Sheet sheet = excel['Adjustments'];
      sheet.isRTL = true;
      sheet.appendRow(<CellValue>[
        TextCellValue('نوع'),
        TextCellValue('نام'),
        TextCellValue('مبلغ'),
        TextCellValue('مشمول بیمه'),
        TextCellValue('مشمول مالیات'),
        TextCellValue('توضیح'),
      ]);
      int rowIndex = 1;
      for (final MonthlyAdjustment entry in adjustments) {
        final bool isBenefit = entry.kind == AdjustmentKind.benefit;
        sheet.appendRow(<CellValue>[
          TextCellValue(isBenefit ? 'مزایا' : 'کسورات'),
          TextCellValue(entry.name),
          IntCellValue(entry.amountRial),
          TextCellValue(
              isBenefit ? (entry.insurable ? 'بله' : 'خیر') : 'خیر'),
          TextCellValue(isBenefit ? (entry.taxable ? 'بله' : 'خیر') : 'خیر'),
          TextCellValue(entry.note),
        ]);
        sheet
            .cell(CellIndex.indexByColumnRow(
                columnIndex: 2, rowIndex: rowIndex))
            .cellStyle = rightStyle;
        rowIndex += 1;
      }
    }

    excel.setDefaultSheet('کارکرد روزانه');
    final List<int>? bytes = excel.save();
    return Uint8List.fromList(bytes ?? <int>[]);
  }

  Mission? _missionFor(DateTime date, List<Mission> missions) {
    for (final Mission mission in missions) {
      if (mission.covers(date)) return mission;
    }
    return null;
  }
}
