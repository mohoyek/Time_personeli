import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../core/labels.dart';
import '../core/work_intervals.dart';
import '../models/app_settings.dart';
import '../models/jalali_month.dart';
import '../models/law_parameters.dart';
import '../models/mission.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import 'attendance_service.dart';
import 'pdf_text_shaper.dart';

/// Everything a PDF template may show. Passing the saved snapshot here (not a
/// fresh calculation) is what makes reprints identical.
class PdfReportData {
  const PdfReportData({
    required this.settings,
    required this.month,
    required this.parameters,
    required this.result,
    required this.workDays,
    required this.missions,
  });

  final AppSettings settings;
  final JalaliMonth month;
  final LawParameters parameters;
  final PayrollResult result;
  final List<WorkDay> workDays;
  final List<Mission> missions;
}

/// A swappable PDF template.
///
/// `AttendanceReportTemplate` prints work days and hours only.
/// `PayslipTemplate` prints earnings, deductions and net pay.
abstract class PdfReportTemplate {
  const PdfReportTemplate();

  String get id;

  String get title;

  pw.Document build(PdfReportData data, PdfTheme theme);
}

/// Fonts and text styles shared by the templates.
class PdfTheme {
  const PdfTheme({
    required this.regular,
    required this.bold,
    required this.primary,
    required this.accent,
  });

  final pw.Font regular;
  final pw.Font bold;
  final PdfColor primary;
  final PdfColor accent;

  pw.ThemeData get themeData => pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        italic: regular,
        boldItalic: bold,
      );

  pw.TextStyle get titleStyle => pw.TextStyle(
        font: bold,
        fontSize: 16,
        color: primary,
      );

  pw.TextStyle get bodyStyle => pw.TextStyle(font: regular, fontSize: 10);

  pw.TextStyle get smallStyle => pw.TextStyle(
        font: regular,
        fontSize: 8,
        color: const PdfColor.fromInt(0xFF666666),
      );

  pw.TextStyle get sectionStyle => pw.TextStyle(
        font: bold,
        fontSize: 12,
        color: primary,
      );
}

/// One item of a summary strip.
class PdfSummaryItem {
  const PdfSummaryItem(this.label, this.value);

  final String label;
  final String value;
}

/// One earnings or deductions table with its total.
class PdfAmountSection {
  const PdfAmountSection({
    required this.title,
    required this.lines,
    required this.totalLabel,
    required this.totalRial,
  });

  final String title;
  final List<PayrollLine> lines;
  final String totalLabel;
  final int totalRial;
}

/// Header content shared by both reports.
class PdfReportHeaderData {
  const PdfReportHeaderData({
    required this.title,
    required this.personName,
    required this.jobTitle,
    required this.company,
    required this.monthLabel,
    required this.generatedOn,
  });

  final String title;
  final String personName;
  final String jobTitle;
  final String company;
  final String monthLabel;
  final String generatedOn;
}

/// Testable content of the attendance (work) report. It has no money fields.
class AttendanceReportContent {
  const AttendanceReportContent({
    required this.header,
    required this.summary,
    required this.dailyHeaders,
    required this.dailyRows,
    required this.totalsLine,
  });

  final PdfReportHeaderData header;
  final List<PdfSummaryItem> summary;
  final List<String> dailyHeaders;
  final List<List<String>> dailyRows;
  final String totalsLine;

  /// Every visible string of this report, used by tests to prove that no
  /// monetary text is present.
  Iterable<String> get allTexts sync* {
    yield header.title;
    yield header.personName;
    yield header.jobTitle;
    yield header.company;
    yield header.monthLabel;
    yield header.generatedOn;
    for (final PdfSummaryItem item in summary) {
      yield item.label;
      yield item.value;
    }
    yield* dailyHeaders;
    for (final List<String> row in dailyRows) {
      yield* row;
    }
    yield totalsLine;
  }
}

/// Testable content of the payslip.
class PayslipReportContent {
  const PayslipReportContent({
    required this.header,
    required this.summary,
    required this.overtimeModeLine,
    required this.overtimeBasisLine,
    required this.earnings,
    required this.deductions,
    required this.netPayRial,
    required this.identityLine,
    required this.footerNote,
  });

  final PdfReportHeaderData header;
  final List<PdfSummaryItem> summary;
  final String overtimeModeLine;
  final String? overtimeBasisLine;
  final PdfAmountSection earnings;
  final PdfAmountSection deductions;
  final int netPayRial;
  final String identityLine;
  final String footerNote;
}

PdfReportHeaderData _headerData(PdfReportData data, String title) =>
    PdfReportHeaderData(
      title: title,
      personName: data.settings.displayName,
      jobTitle: data.settings.jobTitle.trim(),
      company: data.settings.workplace.trim(),
      monthLabel: data.month.label,
      generatedOn: formatDateLong(DateTime.now()),
    );

List<WorkDay> _monthDays(PdfReportData data) {
  final List<WorkDay> days = data.workDays
      .where((WorkDay day) => data.month.contains(day.date))
      .toList(growable: false)
    ..sort((WorkDay a, WorkDay b) => a.date.compareTo(b.date));
  return days;
}

String _missionOrNote(PdfReportData data, WorkDay day) {
  String? destination;
  if (day.missionId != null) {
    for (final Mission mission in data.missions) {
      if (mission.id == day.missionId) {
        destination = mission.destination;
        break;
      }
    }
  }
  if (destination == null) {
    for (final Mission mission in data.missions) {
      if (mission.covers(day.date)) {
        destination = mission.destination;
        break;
      }
    }
  }
  final List<String> parts = <String>[];
  final String destinationText = (destination ?? '').trim();
  if (destinationText.isNotEmpty) parts.add(destinationText);
  final String note = day.note.trim();
  if (note.isNotEmpty) parts.add(note);
  return parts.isEmpty ? '-' : parts.join(' • ');
}

List<PdfSummaryItem> _summaryItems(PayrollResult result) => <PdfSummaryItem>[
      PdfSummaryItem('روز کارکرد', toPersianDigits(result.workedDays)),
      PdfSummaryItem('ساعت عادی', formatHours(result.regularHours)),
      PdfSummaryItem('اضافه‌کاری', formatMinutes(result.overtimeMinutes)),
      PdfSummaryItem(
        result.shiftWorkEnabled ? 'نوبت‌کاری' : 'شب‌کاری',
        formatHours(result.shiftWorkEnabled
            ? result.shiftWorkHours
            : result.nightHours),
      ),
      PdfSummaryItem('ماموریت', '${toPersianDigits(result.missionDays)} روز'),
    ];

/// Builds the attendance report content. No monetary value is read or added.
AttendanceReportContent buildAttendanceReportContent(PdfReportData data) {
  final List<WorkDay> days = _monthDays(data);
  double regularTotal = 0;
  int overtimeTotal = 0;
  double nightTotal = 0;
  int workedTotalMinutes = 0;
  int holidayDays = 0;
  int leaveDays = 0;
  final bool shiftEnabled = data.result.shiftWorkEnabled;
  final List<List<String>> rows = <List<String>>[];
  for (final WorkDay day in days) {
    regularTotal += day.regularHours;
    overtimeTotal += day.overtimeMinutes;
    nightTotal += day.nightHours;
    if (day.isHoliday) holidayDays += 1;
    if (day.leaveType != null) leaveDays += 1;
    final int workedMinutes = day.displayWorkedMinutes(
      fallbackBreakMinutes: data.settings.defaultBreakMinutes,
    );
    workedTotalMinutes += workedMinutes;
    final String intervalsText = day.intervals.isNotEmpty
        ? formatIntervalsCompact(day.intervals)
        : (day.clockInMinutes != null && day.clockOutMinutes != null
            ? formatIntervalRange(
                day.clockInMinutes!,
                day.clockOutMinutes!,
              )
            : '-');
    rows.add(<String>[
      formatDate(day.date),
      formatWeekday(day.date),
      formatHours(day.regularHours),
      formatMinutesCompact(day.overtimeMinutes),
      formatHours(day.nightHours),
      day.isHoliday ? 'بله' : '-',
      day.leaveType == null ? '-' : leaveTypeLabel(day.leaveType!),
      _missionOrNote(data, day),
      intervalsText,
      workedMinutes == 0 ? '-' : formatMinutesCompact(workedMinutes),
      if (shiftEnabled)
        day.shiftType == null ? '-' : shiftTypeLabel(day.shiftType),
    ]);
  }
  return AttendanceReportContent(
    header: _headerData(data, 'گزارش کارکرد'),
    summary: _summaryItems(data.result),
    dailyHeaders: const <String>[
      'تاریخ',
      'روز',
      'ساعت عادی',
      'اضافه‌کاری',
      'شب‌کاری',
      'تعطیل',
      'مرخصی',
      'ماموریت/یادداشت',
      'بازه‌ها',
      'جمع کارکرد',
      if (shiftEnabled) 'نوبت‌کاری',
    ],
    dailyRows: rows,
    totalsLine: 'جمع: ساعت عادی ${formatHours(regularTotal)} • '
        'اضافه‌کاری ${formatMinutes(overtimeTotal)} • '
        'شب‌کاری ${formatHours(nightTotal)} • '
        'جمع کارکرد ${formatMinutesCompact(workedTotalMinutes)} • '
        'تعطیل ${toPersianDigits(holidayDays)} روز • '
        'مرخصی ${toPersianDigits(leaveDays)} روز',
  );
}

/// Builds the payslip content.
PayslipReportContent buildPayslipReportContent(PdfReportData data) {
  final PayrollResult result = data.result;
  final AppSettings settings = data.settings;
  final List<String> identityParts = <String>[];
  if (settings.personnelCode.trim().isNotEmpty) {
    identityParts.add('کد پرسنلی: ${settings.personnelCode.trim()}');
  }
  if (settings.insuranceNumber.trim().isNotEmpty) {
    identityParts.add('شماره بیمه: ${settings.insuranceNumber.trim()}');
  }
  final String note = settings.printNote.trim();
  final String footerNote = note.isEmpty
      ? 'قوانین اعمال‌شده: ${result.ruleVersionLabel}'
      : note;
  final String? overtimeBasisLine =
      result.dailyBasisOvertimeMinutes != result.monthlyBasisOvertimeMinutes
          ? 'اضافه‌کاری بر مبنای روزانه: '
              '${formatMinutes(result.dailyBasisOvertimeMinutes)} — '
              'بر مبنای ماهانه: '
              '${formatMinutes(result.monthlyBasisOvertimeMinutes)} — '
              'مبنای محاسبه: '
              '${result.overtimeBasis == 'monthly' ? 'ماهانه' : 'روزانه'}'
          : null;
  return PayslipReportContent(
    header: _headerData(data, 'فیش حقوقی'),
    summary: _summaryItems(result),
    overtimeModeLine:
        'نحوه محاسبه اضافه‌کاری: ${overtimeModeLabel(result.overtimeMode)}',
    overtimeBasisLine: overtimeBasisLine,
    earnings: PdfAmountSection(
      title: 'حقوق و مزایا',
      lines: result.earningLines,
      totalLabel: 'جمع حقوق و مزایا',
      totalRial: result.grossEarningsRial,
    ),
    deductions: PdfAmountSection(
      title: 'کسورات',
      lines: result.deductionLines,
      totalLabel: 'جمع کسورات',
      totalRial: result.totalDeductionsRial,
    ),
    netPayRial: result.netPayRial,
    identityLine: identityParts.join(' • '),
    footerNote: footerNote,
  );
}

/// A4 attendance (work) report: header, summary strip, daily table and
/// hour/day totals only. It never contains any monetary amount.
class AttendanceReportTemplate extends PdfReportTemplate {
  const AttendanceReportTemplate();

  @override
  String get id => 'attendance_report';

  @override
  String get title => 'گزارش کارکرد';

  @override
  pw.Document build(PdfReportData data, PdfTheme theme) {
    final AttendanceReportContent content =
        buildAttendanceReportContent(data);
    final pw.Document document = pw.Document(
      theme: theme.themeData,
      title: '${content.header.title} - ${content.header.monthLabel}',
      author: content.header.personName,
      creator: 'Time Personeli',
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
        textDirection: pw.TextDirection.rtl,
        theme: theme.themeData,
        header: (pw.Context context) => _header(content.header, theme),
        footer: (pw.Context context) => _footer(
          footerNote: 'کارکرد ${content.header.monthLabel}',
          pageNumber: context.pageNumber,
          pagesCount: context.pagesCount,
          theme: theme,
        ),
        build: (pw.Context context) => <pw.Widget>[
          pw.SizedBox(height: 10),
          _summaryStrip(content.summary, theme),
          pw.SizedBox(height: 14),
          _text('کارکرد ماه', style: theme.sectionStyle),
          pw.SizedBox(height: 6),
          _dailyTable(content, theme, context),
          pw.SizedBox(height: 8),
          _text(content.totalsLine, style: theme.smallStyle),
        ],
      ),
    );
    return document;
  }
}

/// A4 payslip: header, summary strip, earnings and deductions tables, net-pay
/// box, signatures and a footer with identity details and page number.
class PayslipTemplate extends PdfReportTemplate {
  const PayslipTemplate();

  @override
  String get id => 'payslip';

  @override
  String get title => 'فیش حقوقی';

  @override
  pw.Document build(PdfReportData data, PdfTheme theme) {
    final PayslipReportContent content = buildPayslipReportContent(data);
    final pw.Document document = pw.Document(
      theme: theme.themeData,
      title: '${content.header.title} - ${content.header.monthLabel}',
      author: content.header.personName,
      creator: 'Time Personeli',
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
        textDirection: pw.TextDirection.rtl,
        theme: theme.themeData,
        header: (pw.Context context) => _header(content.header, theme),
        footer: (pw.Context context) => _footer(
          footerNote: content.footerNote,
          identityLine: content.identityLine,
          pageNumber: context.pageNumber,
          pagesCount: context.pagesCount,
          theme: theme,
        ),
        build: (pw.Context context) => <pw.Widget>[
          pw.SizedBox(height: 10),
          _summaryStrip(content.summary, theme),
          pw.SizedBox(height: 6),
          _text(content.overtimeModeLine, style: theme.smallStyle),
          if (content.overtimeBasisLine != null) ...<pw.Widget>[
            pw.SizedBox(height: 4),
            _text(content.overtimeBasisLine!, style: theme.smallStyle),
          ],
          pw.SizedBox(height: 14),
          _amountTable(content.earnings, theme),
          pw.SizedBox(height: 12),
          _amountTable(content.deductions, theme),
          pw.SizedBox(height: 12),
          _netBox(content.netPayRial, theme),
          pw.SizedBox(height: 22),
          _signatures(theme),
        ],
      ),
    );
    return document;
  }
}

/// One PDF text run: shapes Persian/Arabic letters and forces RTL bidi.
pw.Text _text(
  String text, {
  pw.TextStyle? style,
  pw.TextAlign? textAlign,
}) =>
    pw.Text(
      shapePdfText(text),
      style: style,
      textAlign: textAlign,
      textDirection: pw.TextDirection.rtl,
    );

pw.Widget _header(PdfReportHeaderData header, PdfTheme theme) {
  return pw.Container(
    padding: const pw.EdgeInsets.only(bottom: 8),
    decoration: pw.BoxDecoration(
      border: pw.Border(
        bottom: pw.BorderSide(color: theme.primary, width: 1.2),
      ),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              _text(header.personName, style: theme.titleStyle),
              pw.SizedBox(height: 2),
              _text(
                <String>[
                  if (header.jobTitle.isNotEmpty) header.jobTitle,
                  if (header.company.isNotEmpty) header.company,
                ].join(' - '),
                style: theme.smallStyle,
              ),
            ],
          ),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: <pw.Widget>[
            _text(header.title, style: theme.bodyStyle),
            pw.SizedBox(height: 2),
            _text(header.monthLabel, style: theme.sectionStyle),
            pw.SizedBox(height: 2),
            _text(
              'تاریخ تهیه: ${header.generatedOn}',
              style: theme.smallStyle,
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _footer({
  required String footerNote,
  required int pageNumber,
  required int pagesCount,
  required PdfTheme theme,
  String identityLine = '',
}) {
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(
      border: pw.Border(
        top: pw.BorderSide(color: PdfColors.grey400, width: 0.6),
      ),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              if (identityLine.isNotEmpty)
                _text(identityLine, style: theme.smallStyle),
              _text(footerNote, style: theme.smallStyle),
            ],
          ),
        ),
        _text(
          'صفحه ${toPersianDigits(pageNumber)}'
          ' از ${toPersianDigits(pagesCount)}',
          style: theme.smallStyle,
        ),
      ],
    ),
  );
}

pw.Widget _summaryStrip(List<PdfSummaryItem> items, PdfTheme theme) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 10),
    decoration: pw.BoxDecoration(
      color: theme.accent,
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: items
          .map(
            (PdfSummaryItem item) => pw.Column(
              children: <pw.Widget>[
                _text(item.value, style: theme.sectionStyle),
                pw.SizedBox(height: 2),
                _text(item.label, style: theme.smallStyle),
              ],
            ),
          )
          .toList(growable: false),
    ),
  );
}

pw.Widget _dailyTable(
  AttendanceReportContent content,
  PdfTheme theme,
  pw.Context context,
) {
  if (content.dailyRows.isEmpty) {
    return _text(
      'برای این ماه کارکردی ثبت نشده است.',
      style: theme.smallStyle,
    );
  }
  return pw.TableHelper.fromTextArray(
    context: context,
    headers: content.dailyHeaders
        .map(shapePdfText)
        .toList(growable: false),
    data: content.dailyRows
        .map((List<String> row) =>
            row.map(shapePdfText).toList(growable: false))
        .toList(growable: false),
    headerStyle: pw.TextStyle(font: theme.bold, fontSize: 8.5),
    cellStyle: pw.TextStyle(font: theme.regular, fontSize: 8),
    headerDecoration: pw.BoxDecoration(color: theme.accent),
    headerDirection: pw.TextDirection.rtl,
    tableDirection: pw.TextDirection.rtl,
    cellAlignments: <int, pw.Alignment>{
      for (int i = 0; i < content.dailyHeaders.length; i++)
        i: pw.Alignment.center,
    },
    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
    cellPadding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
  );
}

pw.Widget _amountTable(PdfAmountSection section, PdfTheme theme) {
  return pw.Container(
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Column(
      children: <pw.Widget>[
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 8),
          decoration: pw.BoxDecoration(color: theme.accent),
          child: _text(section.title, style: theme.sectionStyle),
        ),
        ...section.lines.map(
          (PayrollLine line) => pw.Container(
            padding:
                const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                _text(line.label, style: theme.bodyStyle),
                _text(formatNumber(line.amountRial), style: theme.bodyStyle),
              ],
            ),
          ),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              _text(
                section.totalLabel,
                style: pw.TextStyle(font: theme.bold, fontSize: 10),
              ),
              _text(
                formatNumber(section.totalRial),
                style: pw.TextStyle(font: theme.bold, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

pw.Widget _netBox(int netPayRial, PdfTheme theme) {
  return pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 9, horizontal: 12),
    decoration: pw.BoxDecoration(
      color: theme.primary,
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        _text(
          'خالص پرداختی',
          style: pw.TextStyle(
            font: theme.bold,
            fontSize: 12,
            color: PdfColors.white,
          ),
        ),
        _text(
          '${formatNumber(netPayRial)} ریال',
          style: pw.TextStyle(
            font: theme.bold,
            fontSize: 13,
            color: PdfColors.white,
          ),
        ),
      ],
    ),
  );
}

pw.Widget _signatures(PdfTheme theme) {
  pw.Widget box(String title) => pw.Expanded(
        child: pw.Column(
          children: <pw.Widget>[
            _text(title, style: theme.smallStyle),
            pw.SizedBox(height: 34),
            pw.Container(
              width: double.infinity,
              height: 0.6,
              color: PdfColors.grey400,
            ),
          ],
        ),
      );
  return pw.Row(
    children: <pw.Widget>[
      box('امضای کارمند'),
      pw.SizedBox(width: 24),
      box('مهر و امضای کارفرما'),
    ],
  );
}
