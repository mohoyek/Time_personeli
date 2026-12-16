import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../models/jalali_month.dart';
import '../../models/monthly_calc.dart';
import '../../models/payroll_result.dart';
import '../../providers/app_providers.dart';
import '../../services/file_share_service.dart';
import '../../services/month_payroll_service.dart';
import '../../services/pdf_templates.dart';
import '../theme.dart';
import '../widgets/month_selector.dart';
import '../widgets/page_body.dart';
import 'pdf_preview_screen.dart';

enum _ReportKind { attendance, payslip }

/// Monthly Excel export and the two PDF reports: work report and payslip.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  bool _busy = false;
  String? _lastExportPath;

  @override
  Widget build(BuildContext context) {
    final JalaliMonth month = ref.watch(selectedMonthProvider);
    final MonthlyCalc? saved = ref.watch(monthCalcProvider).asData?.value;
    final AppPalette palette = context.palette;

    return Scaffold(
      appBar: AppBar(title: const Text('گزارش‌ها و خروجی')),
      body: PageBody(
        maxWidth: 760,
        child: ListView(
          children: <Widget>[
            const MonthSelector(),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: saved == null ? palette.noticeBg : palette.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                saved == null
                    ? 'این ماه ذخیره نشده است؛ خروجی از محاسبه پیش‌نمایش ساخته می‌شود. '
                        'برای تثبیت اعداد، در تب «حقوق» نتیجه را ذخیره کنید.'
                    : 'این خروجی از محاسبه ذخیره‌شده ساخته می‌شود و با تغییر قوانین عوض نمی‌شود.',
                style: const TextStyle(fontSize: 11.5, height: 1.7),
              ),
            ),
            const SizedBox(height: 14),
            _reportCard(
              month: month,
              kind: _ReportKind.attendance,
              title: 'گزارش کارکرد',
              subtitle: 'روزها، ساعات و جمع کارکرد؛ بدون هیچ مبلغی',
              printLabel: 'چاپ گزارش کارکرد',
            ),
            const SizedBox(height: 10),
            _reportCard(
              month: month,
              kind: _ReportKind.payslip,
              title: 'فیش حقوقی',
              subtitle: 'حقوق و مزایا، کسورات، خالص پرداختی و امضا',
              printLabel: 'چاپ فیش حقوقی',
            ),
            const SizedBox(height: 10),
            _actionTile(
              icon: Icons.table_view_outlined,
              title: 'خروجی اکسل (XLSX)',
              subtitle: 'برگه کارکرد روزانه + خلاصه ماه با مبالغ',
              onTap: _busy ? null : () => _exportExcel(month),
            ),
            if (_busy) ...<Widget>[
              const SizedBox(height: 16),
              const LinearProgressIndicator(minHeight: 2),
            ],
            if (_lastExportPath != null) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                'آخرین فایل: ${_lastExportPath!}',
                style: TextStyle(fontSize: 10.5, color: palette.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _reportCard({
    required JalaliMonth month,
    required _ReportKind kind,
    required String title,
    required String subtitle,
    required String printLabel,
  }) {
    final AppPalette palette = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: palette.primarySoft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    kind == _ReportKind.attendance
                        ? Icons.event_note_outlined
                        : Icons.receipt_long_outlined,
                    size: 20,
                    color: palette.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : () => _printPdf(month, kind),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: Text(printLabel),
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        _busy ? null : () => _previewPdf(month, kind),
                    icon: const Icon(Icons.visibility_outlined, size: 17),
                    label: const Text('پیش‌نمایش'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _sharePdf(month, kind),
                    icon: const Icon(Icons.ios_share_outlined, size: 17),
                    label: const Text('اشتراک'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: context.palette.primarySoft,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 20, color: context.palette.primary),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 10.5, color: context.palette.textMuted),
        ),
        trailing: const Icon(Icons.chevron_left, size: 18),
      ),
    );
  }

  String _fileName(JalaliMonth month, _ReportKind kind) =>
      kind == _ReportKind.attendance
          ? 'karkard_${month.key}.pdf'
          : 'payslip_${month.key}.pdf';

  String _reportTitle(_ReportKind kind) =>
      kind == _ReportKind.attendance ? 'گزارش کارکرد' : 'فیش حقوقی';

  Future<Uint8List> _renderPdf(JalaliMonth month, _ReportKind kind) async {
    final PdfReportData data = await _buildPdfData(month);
    if (kind == _ReportKind.attendance) {
      return ref.read(pdfReportServiceProvider).renderAttendanceReport(data);
    }
    return ref.read(pdfReportServiceProvider).renderPayslip(data);
  }

  Future<PdfReportData> _buildPdfData(JalaliMonth month) async {
    final MonthPayrollService service = ref.read(monthPayrollServiceProvider);
    final PayrollInputs inputs = await service.loadInputs(month);
    final MonthlyCalc? saved =
        await ref.read(repositoryProvider).monthlyCalc(month.key);
    final PayrollResult result = saved?.result ?? service.compute(inputs);
    return PdfReportData(
      settings: ref.read(settingsProvider),
      month: month,
      parameters: saved?.parameters ?? inputs.parameters,
      result: result,
      workDays: inputs.workDays,
      missions: inputs.missions,
    );
  }

  Future<void> _previewPdf(JalaliMonth month, _ReportKind kind) async {
    setState(() => _busy = true);
    try {
      final Uint8List bytes = await _renderPdf(month, kind);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => PdfPreviewScreen(
            bytes: bytes,
            fileName: _fileName(month, kind),
            title: 'پیش‌نمایش ${_reportTitle(kind)}',
          ),
        ),
      );
    } catch (error) {
      _message('ساخت PDF ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printPdf(JalaliMonth month, _ReportKind kind) async {
    setState(() => _busy = true);
    try {
      final Uint8List bytes = await _renderPdf(month, kind);
      final bool ok = await ref.read(printingServiceProvider).printPdf(bytes);
      _message(ok ? 'پنجره چاپ باز شد.' : 'چاپ در دسترس نبود.');
    } catch (error) {
      _message('ساخت PDF ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePdf(JalaliMonth month, _ReportKind kind) async {
    setState(() => _busy = true);
    try {
      final Uint8List bytes = await _renderPdf(month, kind);
      final String fileName = _fileName(month, kind);
      final bool shared = await ref
          .read(printingServiceProvider)
          .sharePdf(bytes, fileName);
      if (!shared) {
        const FileShareService fileShare = FileShareService();
        final String path = await fileShare.saveToTemp(fileName, bytes);
        await fileShare.shareFile(
          path,
          subject: '${_reportTitle(kind)} ${month.label}',
        );
        if (mounted) setState(() => _lastExportPath = path);
      }
    } catch (error) {
      _message('اشتراک PDF ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportExcel(JalaliMonth month) async {
    setState(() => _busy = true);
    try {
      final MonthPayrollService service = ref.read(monthPayrollServiceProvider);
      final PayrollInputs inputs = await service.loadInputs(month);
      final MonthlyCalc? saved =
          await ref.read(repositoryProvider).monthlyCalc(month.key);
      final PayrollResult result = saved?.result ?? service.compute(inputs);
      final AppSettings settings = ref.read(settingsProvider);
      final Uint8List bytes =
          ref.read(excelExportServiceProvider).buildMonthlyWorkbook(
                settings: settings,
                month: month,
                workDays: inputs.workDays,
                missions: inputs.missions,
                result: result,
                ruleLabel: saved?.lawVersionLabel ??
                    inputs.lawVersion?.label ??
                    'پیش‌فرض',
              );
      const FileShareService fileShare = FileShareService();
      final String path =
          await fileShare.saveToTemp('karkard_${month.key}.xlsx', bytes);
      final bool shared =
          await fileShare.shareFile(path, subject: 'کارکرد ${month.label}');
      if (!mounted) return;
      setState(() => _lastExportPath = path);
      if (!shared) {
        _message('فایل ساخته شد اما اشتراک‌گذاری در دسترس نبود: $path');
      }
    } catch (error) {
      _message('ساخت اکسل ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }
}
