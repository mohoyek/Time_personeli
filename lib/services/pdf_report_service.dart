import 'dart:typed_data';

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:pdf/pdf.dart' show PdfColor;
import 'package:pdf/widgets.dart' as pw;

import 'pdf_templates.dart';

/// Loads the embedded Vazirmatn font and renders a template.
///
/// Templates are looked up by id, so adding a payslip template in phase 2 is
/// a one-line registration here.
class PdfReportService {
  const PdfReportService();

  static const String summaryTemplateId = 'monthly_summary';

  /// All available templates. Phase 2 registers `payslip` here.
  static final Map<String, PdfReportTemplate> templates =
      <String, PdfReportTemplate>{
    summaryTemplateId: const MonthlySummaryTemplate(),
  };

  PdfReportTemplate template(String id) =>
      templates[id] ?? const MonthlySummaryTemplate();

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

  Future<Uint8List> renderMonthlySummary(PdfReportData data) =>
      render(template(summaryTemplateId), data);

  Future<pw.Font> _font(String asset) async {
    final ByteData bytes = await rootBundle.load(asset);
    return pw.Font.ttf(bytes);
  }
}
