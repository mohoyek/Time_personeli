import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../models/app_settings.dart';
import '../../models/jalali_month.dart';
import '../../models/monthly_calc.dart';
import '../../models/payroll_result.dart';
import '../../providers/app_providers.dart';
import '../../services/excel_export_service.dart';
import '../../services/file_share_service.dart';
import '../../services/month_payroll_service.dart';
import '../../services/pdf_report_service.dart';
import '../../services/pdf_templates.dart';
import '../theme.dart';
import '../widgets/month_selector.dart';
import '../widgets/page_body.dart';
import 'pdf_preview_screen.dart';

/// Monthly Excel export and PDF preview / print.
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
                color: saved == null
                    ? const Color(0xFFFFF4E6)
                    : AppColors.primarySoft,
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
            _actionTile(
              icon: Icons.picture_as_pdf_outlined,
              title: 'پیش‌نمایش و چاپ PDF',
              subtitle: 'قالب A4 با فونت وزیرمتن و تاریخ شمسی',
              onTap: _busy ? null : () => _previewPdf(month),
            ),
            const SizedBox(height: 10),
            _actionTile(
              icon: Icons.print_outlined,
              title: 'چاپ مستقیم',
              subtitle: 'باز شدن پنجره چاپ سیستم',
              onTap: _busy ? null : () => _printPdf(month),
            ),
            const SizedBox(height: 10),
            _actionTile(
              icon: Icons.ios_share_outlined,
              title: 'اشتراک یا ذخیره PDF',
              subtitle: 'ارسال به برنامه دیگر یا ذخیره فایل',
              onTap: _busy ? null : () => _sharePdf(month),
            ),
            const SizedBox(height: 10),
            _actionTile(
              icon: Icons.table_view_outlined,
              title: 'خروجی اکسل (XLSX)',
              subtitle: 'برگه کارکرد روزانه + برگه خلاصه ماه',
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
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
              ),
            ],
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
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 20, color: AppColors.primary),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
        ),
        trailing: const Icon(Icons.chevron_left, size: 18),
      ),
    );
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

  Future<void> _previewPdf(JalaliMonth month) async {
    setState(() => _busy = true);
    try {
      final PdfReportData data = await _buildPdfData(month);
      final Uint8List bytes =
          await ref.read(pdfReportServiceProvider).renderMonthlySummary(data);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => PdfPreviewScreen(
            bytes: bytes,
            fileName: 'payroll_${month.key}.pdf',
          ),
        ),
      );
    } catch (error) {
      _message('ساخت PDF ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printPdf(JalaliMonth month) async {
    setState(() => _busy = true);
    try {
      final PdfReportData data = await _buildPdfData(month);
      final Uint8List bytes =
          await ref.read(pdfReportServiceProvider).renderMonthlySummary(data);
      final bool ok = await ref.read(printingServiceProvider).printPdf(bytes);
      _message(ok ? 'پنجره چاپ باز شد.' : 'چاپ در دسترس نبود.');
    } catch (error) {
      _message('ساخت PDF ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePdf(JalaliMonth month) async {
    setState(() => _busy = true);
    try {
      final PdfReportData data = await _buildPdfData(month);
      final Uint8List bytes =
          await ref.read(pdfReportServiceProvider).renderMonthlySummary(data);
      final bool shared = await ref
          .read(printingServiceProvider)
          .sharePdf(bytes, 'payroll_${month.key}.pdf');
      if (!shared) {
        const FileShareService fileShare = FileShareService();
        final String path =
            await fileShare.saveToTemp('payroll_${month.key}.pdf', bytes);
        await fileShare.shareFile(path, subject: 'فیش ${month.label}');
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
