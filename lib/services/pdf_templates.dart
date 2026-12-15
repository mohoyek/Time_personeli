import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/format.dart';
import '../models/app_settings.dart';
import '../models/jalali_month.dart';
import '../models/law_parameters.dart';
import '../models/mission.dart';
import '../models/payroll_result.dart';
import '../models/work_day.dart';
import '../core/labels.dart';
import 'attendance_service.dart';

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
/// Phase 2 adds a `PayslipTemplate` and registers it; the payroll engine and
/// the saved `PayrollResult` stay untouched.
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

/// A4 monthly summary: header, work totals, payroll breakdown, daily rows,
/// then a signature area. This is the only template needed in phase 1.
class MonthlySummaryTemplate extends PdfReportTemplate {
  const MonthlySummaryTemplate();

  @override
  String get id => 'monthly_summary';

  @override
  String get title => 'خلاصه ماهانه';

  @override
  pw.Document build(PdfReportData data, PdfTheme theme) {
    final pw.Document document = pw.Document(
      theme: theme.themeData,
      title: '${data.settings.displayName} - ${data.month.label}',
      author: data.settings.displayName,
      creator: 'Time Personeli',
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
        textDirection: pw.TextDirection.rtl,
        theme: theme.themeData,
        header: (pw.Context context) => _header(data, theme),
        footer: (pw.Context context) => _footer(data, theme, context),
        build: (pw.Context context) => <pw.Widget>[
          pw.SizedBox(height: 10),
          _summaryStrip(data, theme),
          pw.SizedBox(height: 6),
          pw.Text(
            'نحوه محاسبه اضافه‌کاری: '
            '${overtimeModeLabel(data.result.overtimeMode)}',
            style: theme.smallStyle,
          ),
          if (data.result.dailyBasisOvertimeMinutes !=
              data.result.monthlyBasisOvertimeMinutes) ...<pw.Widget>[
            pw.SizedBox(height: 4),
            pw.Text(
              'اضافه‌کاری بر مبنای روزانه: '
              '${formatMinutes(data.result.dailyBasisOvertimeMinutes)} — '
              'بر مبنای ماهانه: '
              '${formatMinutes(data.result.monthlyBasisOvertimeMinutes)} — '
              'مبنای محاسبه: '
              '${data.result.overtimeBasis == 'monthly' ? 'ماهانه' : 'روزانه'}',
              style: theme.smallStyle,
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Text('کارکرد ماه', style: theme.sectionStyle),
          pw.SizedBox(height: 6),
          _dailyTable(data, theme),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Expanded(child: _earnings(data, theme)),
              pw.SizedBox(width: 12),
              pw.Expanded(child: _deductions(data, theme)),
            ],
          ),
          if (data.result.monthEarningLines.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 12),
            _amountTable(
              title: 'مزایای ماه',
              lines: data.result.monthEarningLines
                  .map((PayrollLine line) => MapEntry<String, String>(
                      line.label, formatNumber(line.amountRial)))
                  .toList(growable: false),
              totalLabel: 'جمع مزایای ماه',
              totalValue: formatNumber(data.result.monthEarningLines.fold<int>(
                  0, (int sum, PayrollLine line) => sum + line.amountRial)),
              theme: theme,
            ),
          ],
          if (data.result.monthDeductionLines.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 12),
            _amountTable(
              title: 'کسورات ماه',
              lines: data.result.monthDeductionLines
                  .map((PayrollLine line) => MapEntry<String, String>(
                      line.label, formatNumber(line.amountRial)))
                  .toList(growable: false),
              totalLabel: 'جمع کسورات ماه',
              totalValue: formatNumber(data.result.customDeductionsRial),
              theme: theme,
            ),
          ],
          pw.SizedBox(height: 12),
          _netBox(data, theme),
          pw.SizedBox(height: 22),
          _signatures(theme),
        ],
      ),
    );
    return document;
  }

  pw.Widget _header(PdfReportData data, PdfTheme theme) {
    final AppSettings settings = data.settings;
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
                pw.Text(settings.displayName, style: theme.titleStyle),
                pw.SizedBox(height: 2),
                pw.Text(
                  <String>[
                    if (settings.jobTitle.trim().isNotEmpty) settings.jobTitle,
                    if (settings.workplace.trim().isNotEmpty) settings.workplace,
                  ].join(' - '),
                  style: theme.smallStyle,
                ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: <pw.Widget>[
              pw.Text('فیش کارکرد و حقوق', style: theme.bodyStyle),
              pw.SizedBox(height: 2),
              pw.Text(data.month.label, style: theme.sectionStyle),
              pw.SizedBox(height: 2),
              pw.Text(
                'تاریخ تهیه: ${formatDateLong(DateTime.now())}',
                style: theme.smallStyle,
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _footer(PdfReportData data, PdfTheme theme, pw.Context context) {
    final String note = data.settings.printNote.trim();
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey400, width: 0.6),
        ),
      ),
      child: pw.Row(
        children: <pw.Widget>[
          pw.Expanded(
            child: pw.Text(
              note.isEmpty ? 'قوانین اعمال‌شده: ${data.result.ruleVersionLabel}'
                  : note,
              style: theme.smallStyle,
            ),
          ),
          pw.Text(
            'صفحه ${toPersianDigits(context.pageNumber)}'
            ' از ${toPersianDigits(context.pagesCount)}',
            style: theme.smallStyle,
          ),
        ],
      ),
    );
  }

  pw.Widget _summaryStrip(PdfReportData data, PdfTheme theme) {
    final PayrollResult result = data.result;
    final List<List<String>> items = <List<String>>[
      <String>['روز کارکرد', toPersianDigits(result.workedDays)],
      <String>['ساعت عادی', formatHours(result.regularHours)],
      <String>['اضافه‌کاری', formatMinutes(result.overtimeMinutes)],
      <String>['شب‌کاری', formatHours(result.nightHours)],
      <String>['ماموریت', '${toPersianDigits(result.missionDays)} روز'],
    ];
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
              (List<String> item) => pw.Column(
                children: <pw.Widget>[
                  pw.Text(item[1], style: theme.sectionStyle),
                  pw.SizedBox(height: 2),
                  pw.Text(item[0], style: theme.smallStyle),
                ],
              ),
            )
            .toList(growable: false),
      ),
    );
  }

  pw.Widget _dailyTable(PdfReportData data, PdfTheme theme) {
    final List<WorkDay> days = data.workDays
        .where((WorkDay day) => data.month.contains(day.date))
        .toList(growable: false)
      ..sort((WorkDay a, WorkDay b) => a.date.compareTo(b.date));
    if (days.isEmpty) {
      return pw.Text('برای این ماه کارکردی ثبت نشده است.',
          style: theme.smallStyle);
    }
    return pw.TableHelper.fromTextArray(
      headers: <String>[
        'تاریخ',
        'روز',
        'عادی',
        'اضافه‌کاری',
        'شب‌کاری',
        'تعطیل',
        'مرخصی',
        'ماموریت',
      ],
      data: days
          .map(
            (WorkDay day) => <String>[
              formatDate(day.date),
              formatWeekday(day.date),
              formatHours(day.regularHours),
              formatMinutesCompact(day.overtimeMinutes),
              formatHours(day.nightHours),
              day.isHoliday ? 'بله' : '-',
              day.leaveType == null ? '-' : leaveTypeLabel(day.leaveType!),
              _missionLabel(data.missions, day.date),
            ],
          )
          .toList(growable: false),
      headerStyle: pw.TextStyle(font: theme.bold, fontSize: 8.5),
      cellStyle: pw.TextStyle(font: theme.regular, fontSize: 8),
      headerDecoration: pw.BoxDecoration(color: theme.accent),
      cellAlignments: <int, pw.Alignment>{
        for (int i = 0; i < 8; i++) i: pw.Alignment.center,
      },
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
    );
  }

  String _missionLabel(List<Mission> missions, DateTime date) {
    for (final Mission mission in missions) {
      if (mission.covers(date)) return mission.destination;
    }
    return '-';
  }

  pw.Widget _earnings(PdfReportData data, PdfTheme theme) {
    return _amountTable(
      title: 'حقوق و مزایا',
      lines: data.result.regularEarningLines
          .map((PayrollLine line) =>
              MapEntry<String, String>(line.label, formatNumber(line.amountRial)))
          .toList(growable: false),
      totalLabel: 'جمع حقوق و مزایا',
      totalValue: formatNumber(data.result.grossEarningsRial),
      theme: theme,
    );
  }

  pw.Widget _deductions(PdfReportData data, PdfTheme theme) {
    return _amountTable(
      title: 'کسورات',
      lines: data.result.regularDeductionLines
          .map((PayrollLine line) =>
              MapEntry<String, String>(line.label, formatNumber(line.amountRial)))
          .toList(growable: false),
      totalLabel: 'جمع کسورات',
      totalValue: formatNumber(data.result.totalDeductionsRial),
      theme: theme,
    );
  }

  pw.Widget _amountTable({
    required String title,
    required List<MapEntry<String, String>> lines,
    required String totalLabel,
    required String totalValue,
    required PdfTheme theme,
  }) {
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
            child: pw.Text(title, style: theme.sectionStyle),
          ),
          ...lines.map(
            (MapEntry<String, String> line) => pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Text(line.key, style: theme.bodyStyle),
                  pw.Text(line.value, style: theme.bodyStyle),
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
                pw.Text(totalLabel,
                    style: pw.TextStyle(font: theme.bold, fontSize: 10)),
                pw.Text(totalValue,
                    style: pw.TextStyle(font: theme.bold, fontSize: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _netBox(PdfReportData data, PdfTheme theme) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 9, horizontal: 12),
      decoration: pw.BoxDecoration(
        color: theme.primary,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            'خالص پرداختی',
            style: pw.TextStyle(
              font: theme.bold,
              fontSize: 12,
              color: PdfColors.white,
            ),
          ),
          pw.Text(
            '${formatNumber(data.result.netPayRial)} ریال',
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
              pw.Text(title, style: theme.smallStyle),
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
}
