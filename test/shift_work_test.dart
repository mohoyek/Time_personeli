import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/labels.dart';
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

/// Section 4: shift work parameters, calculation, snapshots, PDF and Excel.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const PayrollService service = PayrollService();
  final JalaliMonth month = JalaliMonth(1404, 9);
  final List<DateTime> days = month.days;

  LawParameters parameters({
    bool enabled = true,
    double morning = 0.10,
    double evening = 0.15,
    double night = 0.20,
  }) =>
      LawParameters.initial().copyWith(
        baseMonthlySalaryRial: 120000000,
        housingAllowanceRial: 0,
        foodAllowanceRial: 0,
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
        missionAllowancePerDayRial: 0,
        taxBrackets: const <TaxBracket>[
          TaxBracket(upToRial: null, rate: 0.10),
        ],
        shiftWorkEnabled: enabled,
        shiftWorkMorningRate: morning,
        shiftWorkEveningRate: evening,
        shiftWorkNightRate: night,
      );

  WorkDay manualDay(
    int index, {
    double regular = 8,
    ShiftType? shift,
    double nightHours = 0,
  }) =>
      WorkDay(
        date: days[index],
        regularHours: regular,
        nightHours: nightHours,
        shiftType: shift,
        updatedAt: DateTime(2025, 1, 1),
      );

  WorkDay floatingDay(
    int index, {
    required ShiftType shift,
    int breakMinutes = 30,
  }) =>
      WorkDay(
        date: days[index],
        breakMinutes: breakMinutes,
        shiftType: shift,
        intervals: <WorkInterval>[
          WorkInterval(
            workDate: days[index],
            startMinutes: 8 * 60,
            endMinutes: 12 * 60,
            createdAt: DateTime(2025, 1, 1),
          ),
          WorkInterval(
            workDate: days[index],
            startMinutes: 13 * 60,
            endMinutes: 17 * 60,
            createdAt: DateTime(2025, 1, 1),
          ),
        ],
        updatedAt: DateTime(2025, 1, 1),
      );

  test('shift work parameters persist and old JSON decodes disabled', () {
    final LawParameters value = parameters();
    final LawParameters decoded = LawParameters.decode(value.encode());
    expect(decoded.shiftWorkEnabled, isTrue);
    expect(decoded.shiftWorkMorningRate, 0.10);
    expect(decoded.shiftWorkEveningRate, 0.15);
    expect(decoded.shiftWorkNightRate, 0.20);
    expect(decoded.nightShiftExtraRate, 0.35);
    expect(value.toJson().containsKey('nightShiftExtraRate'), isTrue);
    expect(value.toJson()['shift_work_enabled'], isTrue);

    final LawParameters old = LawParameters.fromJson(
      <String, dynamic>{'baseMonthlySalaryRial': 120000000},
    );
    expect(old.shiftWorkEnabled, isFalse);
    expect(old.shiftWorkMorningRate, 0);
    expect(old.shiftWorkEveningRate, 0);
    expect(old.shiftWorkNightRate, 0);
    expect(old.nightShiftExtraRate, 0.35);
    // Legacy night shift is hidden from the editor fields but stays readable.
    expect(
      LawParameters.editableFields
          .map((ParamField field) => field.key)
          .toList(),
      isNot(contains('nightShiftExtraRate')),
    );

    final LawParameters negative =
        parameters().copyWith(shiftWorkMorningRate: -0.1);
    expect(negative.validate(), contains('نرخ نوبت‌کاری نباید منفی باشد.'));
  });

  test('morning, evening and night rates are applied to manual regular hours',
      () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: parameters(),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        manualDay(1, shift: ShiftType.morning),
        manualDay(2, shift: ShiftType.evening),
        manualDay(3, shift: ShiftType.night),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    // hourly = 120,000,000 / 30 / 8 = 500,000
    expect(result.shiftWorkEnabled, isTrue);
    expect(result.shiftWorkHours, 24);
    expect(result.shiftWorkMorningHours, 8);
    expect(result.shiftWorkEveningHours, 8);
    expect(result.shiftWorkNightHours, 8);
    expect(result.shiftWorkMorningPayRial, 400000);
    expect(result.shiftWorkEveningPayRial, 600000);
    expect(result.shiftWorkNightPayRial, 800000);
    expect(result.shiftWorkPayRial, 1800000);
    expect(result.grossEarningsRial, 121800000);
    expect(result.insuranceBaseRial, 121800000);
    expect(result.shiftWorkDays, hasLength(3));
    expect(result.shiftWorkDays.first.shiftType, 'morning');
    expect(result.shiftWorkDays.last.shiftType, 'night');

    final PayrollLine line = result.earningLines.firstWhere(
      (PayrollLine line) => line.key == 'shiftWork',
    );
    expect(line.label, 'فوق‌العاده نوبت‌کاری');
    expect(line.amountRial, 1800000);
    expect(result.earningLinesTotalRial, result.grossEarningsRial);
    expect(
      result.netPayRial,
      result.grossEarningsRial - result.totalDeductionsRial,
    );

    // The snapshot round trip keeps the rates, totals and per-day types.
    final PayrollResult decoded = PayrollResult.decode(result.encode());
    expect(decoded.shiftWorkEnabled, isTrue);
    expect(decoded.shiftWorkMorningRate, 0.10);
    expect(decoded.shiftWorkEveningRate, 0.15);
    expect(decoded.shiftWorkNightRate, 0.20);
    expect(decoded.shiftWorkPayRial, 1800000);
    expect(decoded.shiftWorkDays, hasLength(3));
    expect(decoded.netPayRial, result.netPayRial);
  });

  test('disabled shift work pays zero and leaves legacy night shift unchanged',
      () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: parameters(enabled: false),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        manualDay(1, shift: ShiftType.morning, nightHours: 2),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    expect(result.shiftWorkEnabled, isFalse);
    expect(result.shiftWorkPayRial, 0);
    expect(result.shiftWorkHours, 0);
    expect(result.shiftWorkDays, isEmpty);
    expect(
      result.earningLines.any((PayrollLine line) => line.key == 'shiftWork'),
      isFalse,
    );
    // Legacy night shift formula: 2 * 500,000 * 0.35 = 350,000.
    expect(result.nightShiftPayRial, 350000);
    expect(result.grossEarningsRial, 120350000);
  });

  test('floating day uses interval sum minus break as shift base hours', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: parameters(morning: 0.20),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        floatingDay(1, shift: ShiftType.morning),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    // 4h + 4h - 30m break = 7.5h; 7.5 * 500,000 * 0.20 = 750,000.
    expect(result.shiftWorkHours, 7.5);
    expect(result.shiftWorkMorningHours, 7.5);
    expect(result.shiftWorkMorningPayRial, 750000);
    expect(result.shiftWorkPayRial, 750000);
    expect(result.grossEarningsRial, 120750000);
  });

  test('mixed manual and floating month keeps each day shift type', () {
    final PayrollResult result = service.calculate(
      month: month,
      parameters: parameters(morning: 0.10, evening: 0.20),
      ruleVersionLabel: 'test',
      workDays: <WorkDay>[
        manualDay(1, shift: ShiftType.morning),
        floatingDay(2, shift: ShiftType.evening, breakMinutes: 0),
      ],
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );

    expect(result.shiftWorkHours, 16);
    expect(result.shiftWorkMorningHours, 8);
    expect(result.shiftWorkEveningHours, 8);
    expect(result.shiftWorkMorningPayRial, 400000);
    expect(result.shiftWorkEveningPayRial, 800000);
    expect(result.shiftWorkPayRial, 1200000);
    expect(
      result.shiftWorkDays.map((ShiftWorkDayRecord d) => d.shiftType).toList(),
      <String>['morning', 'evening'],
    );
  });

  test('old snapshot without shift work fields keeps its night shift numbers',
      () {
    final Map<String, dynamic> oldJson = <String, dynamic>{
      'monthKey': month.key,
      'ruleVersionLabel': 'قدیمی',
      'computedAt': '2025-01-01T00:00:00.000',
      'nightHours': 4.0,
      'nightShiftPayRial': 700000,
      'grossEarningsRial': 152633333,
      'netPayRial': 141949000,
    };
    final PayrollResult parsed = PayrollResult.fromJson(oldJson);

    expect(parsed.shiftWorkEnabled, isFalse);
    expect(parsed.shiftWorkPayRial, 0);
    expect(parsed.shiftWorkMorningRate, 0);
    expect(parsed.shiftWorkDays, isEmpty);
    expect(parsed.nightHours, 4);
    expect(parsed.nightShiftPayRial, 700000);
    expect(parsed.grossEarningsRial, 152633333);
    expect(parsed.netPayRial, 141949000);
    expect(
      parsed.earningLines.any((PayrollLine line) => line.key == 'shiftWork'),
      isFalse,
    );
  });

  test('PDF content shows shift work line, column and consistent totals', () {
    final LawParameters params = parameters();
    final List<WorkDay> workDays = <WorkDay>[
      manualDay(1, shift: ShiftType.morning),
      manualDay(2, shift: ShiftType.evening),
      manualDay(3, shift: ShiftType.night),
    ];
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: workDays,
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    final PdfReportData data = PdfReportData(
      settings: const AppSettings(),
      month: month,
      parameters: params,
      result: result,
      workDays: workDays,
      missions: const <Mission>[],
    );

    final AttendanceReportContent attendance =
        buildAttendanceReportContent(data);
    expect(attendance.dailyHeaders, contains('نوبت‌کاری'));
    expect(attendance.dailyHeaders.last, 'نوبت‌کاری');
    expect(attendance.dailyRows.first.last, 'صبح‌کاری');
    expect(attendance.dailyRows[1].last, 'عصرکاری');
    expect(attendance.dailyRows[2].last, 'شب‌کاری');
    expect(
      attendance.summary.map((PdfSummaryItem item) => item.label),
      contains('نوبت‌کاری'),
    );

    final PayslipReportContent payslip = buildPayslipReportContent(data);
    final PayrollLine line = payslip.earnings.lines.firstWhere(
      (PayrollLine line) => line.key == 'shiftWork',
    );
    expect(line.label, 'فوق‌العاده نوبت‌کاری');
    expect(line.amountRial, 1800000);
    final int earningsSum = payslip.earnings.lines.fold<int>(
      0,
      (int sum, PayrollLine line) => sum + line.amountRial,
    );
    final int deductionsSum = payslip.deductions.lines.fold<int>(
      0,
      (int sum, PayrollLine line) => sum + line.amountRial,
    );
    expect(earningsSum, payslip.earnings.totalRial);
    expect(earningsSum, result.grossEarningsRial);
    expect(deductionsSum, payslip.deductions.totalRial);
    expect(
      payslip.netPayRial,
      payslip.earnings.totalRial - payslip.deductions.totalRial,
    );
  });

  test('Excel workbook has shift type column and numeric shift work amount',
      () {
    final LawParameters params = parameters();
    final List<WorkDay> workDays = <WorkDay>[
      manualDay(1, shift: ShiftType.morning),
      manualDay(2, shift: ShiftType.evening),
      manualDay(3, shift: ShiftType.night),
    ];
    final PayrollResult result = service.calculate(
      month: month,
      parameters: params,
      ruleVersionLabel: 'test',
      workDays: workDays,
      missions: const <Mission>[],
      computedAt: DateTime(2025, 1, 1),
    );
    final Uint8List bytes = const ExcelExportService().buildMonthlyWorkbook(
      settings: const AppSettings(),
      month: month,
      workDays: workDays,
      missions: const <Mission>[],
      result: result,
      ruleLabel: 'test',
    );

    final Archive archive = ZipDecoder().decodeBytes(bytes);
    final StringBuffer xml = StringBuffer();
    for (final ArchiveFile file in archive.files) {
      final dynamic content = file.content;
      List<int>? data;
      if (content is Uint8List) {
        data = content;
      } else if (content is List<int>) {
        data = content;
      }
      if (data != null) {
        xml.write(utf8.decode(data, allowMalformed: true));
      }
    }
    final String text = xml.toString();
    expect(text, contains('نوبت‌کاری'));
    expect(text, contains('صبح‌کاری'));
    // The shift work amount is stored as a numeric cell value.
    expect(text, contains('1800000'));
  });

  test('shift type labels and storage names map as specified', () {
    expect(shiftTypeLabel(ShiftType.none), 'بدون نوبت');
    expect(shiftTypeLabel(ShiftType.morning), 'صبح‌کاری');
    expect(shiftTypeLabel(ShiftType.evening), 'عصرکاری');
    expect(shiftTypeLabel(ShiftType.night), 'شب‌کاری');
    expect(shiftTypeFromName('morning'), ShiftType.morning);
    expect(shiftTypeFromName('evening'), ShiftType.evening);
    expect(shiftTypeFromName('night'), ShiftType.night);
    expect(shiftTypeFromName('none'), isNull);
    expect(shiftTypeFromName(null), isNull);
  });

  test('work day round trip keeps shift type in the database map', () {
    final WorkDay day = manualDay(1, shift: ShiftType.evening);
    final Map<String, Object?> map = day.toDbMap();
    expect(map['shift_type'], 'evening');
    final WorkDay decoded = WorkDay.fromDbMap(<String, Object?>{
      ...map,
      'id': 1,
    });
    expect(decoded.shiftType, ShiftType.evening);
  });
}
