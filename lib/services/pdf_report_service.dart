import 'dart:typed_data';

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:pdf/pdf.dart' show PdfColor;
import 'package:pdf/widgets.dart' as pw;

import 'pdf_templates.dart';

/// Loads the embedded Vazirmatn font and renders a template.
///
/// Templates are looked up by id, so a new report type is a one-line
/// registration here.
class PdfReportService {
  const PdfReportService();

  static const String attendanceTemplateId = 'attendance_report';
  static const String payslipTemplateId = 'payslip';

  /// All available templates.
  static final Map<String, PdfReportTemplate> templates =
      <String, PdfReportTemplate>{
    attendanceTemplateId: const AttendanceReportTemplate(),
    payslipTemplateId: const PayslipTemplate(),
  };

  PdfReportTemplate template(String id) =>
      templates[id] ?? const PayslipTemplate();

  Future<Uint8List> render(PdfReportTemplate template, PdfReportData data) async {
    final pw.Font regular = await _font('assets/fonts/Vazirmatn-Regular.ttf');
    final pw.Font bold = await _font('assets/fonts/Vazirmatn-Bold.ttf');
    final PdfTheme theme = PdfTheme(
      regular: regular,
      bold: bold,
      primary: PdfColor.fromInt(0xFF1F5F5B),
      accent: PdfColor.fromInt(0xFFF4F7F5),
    );
    final pw.Document document = template.build(data, theme);
    return document.save();
  }

  Future<Uint8List> renderAttendanceReport(PdfReportData data) =>
      render(template(attendanceTemplateId), data);

  Future<Uint8List> renderPayslip(PdfReportData data) =>
      render(template(payslipTemplateId), data);

  /// Kept for callers from the single-report version; renders the payslip.
  Future<Uint8List> renderMonthlySummary(PdfReportData data) =>
      renderPayslip(data);

  Future<pw.Font> _font(String asset) async {
    final ByteData bytes = await rootBundle.load(asset);
    return pw.Font.ttf(bytes);
  }
}
