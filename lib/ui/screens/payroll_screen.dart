import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../models/jalali_month.dart';
import '../../models/monthly_adjustment.dart';
import '../../models/monthly_calc.dart';
import '../../models/payroll_result.dart';
import '../../providers/app_providers.dart';
import '../../services/attendance_service.dart';
import '../theme.dart';
import '../widgets/adjustment_sheet.dart';
import '../widgets/month_selector.dart';
import '../widgets/page_body.dart';

/// Monthly payroll calculation with an explicit, saved snapshot.
class PayrollScreen extends ConsumerWidget {
  const PayrollScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final JalaliMonth month = ref.watch(selectedMonthProvider);
    final MonthlyCalc? saved = ref.watch(monthCalcProvider).asData?.value;
    final PayrollResult? live = ref.watch(liveResultProvider).asData?.value;
    final PayrollResult? result = saved?.result ?? live;
    final List<MonthlyAdjustment> adjustments =
        ref.watch(monthAdjustmentsProvider).asData?.value ??
            <MonthlyAdjustment>[];
    final AppPalette palette = context.palette;

    return PageBody(
      child: ListView(
        children: <Widget>[
          const MonthSelector(),
          const SizedBox(height: 12),
          if (result == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...<Widget>[
            _netCard(palette, result),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      refreshMonthData(ref);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('محاسبه دوباره انجام شد.')),
                      );
                    },
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('محاسبه دوباره'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _save(context, ref, month, saved),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(saved == null ? 'ذخیره نتیجه' : 'به‌روزرسانی ذخیره'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _addAdjustment(
                        context, ref, month, AdjustmentKind.benefit),
                    icon: const Icon(Icons.add_card_outlined, size: 18),
                    label: const Text('افزودن مزایا'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _addAdjustment(
                        context, ref, month, AdjustmentKind.deduction),
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    label: const Text('افزودن کسورات'),
                  ),
                ),
              ],
            ),
            if (adjustments.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              _adjustmentsCard(context, palette, ref, adjustments),
            ],
            const SizedBox(height: 12),
            if (saved != null) _savedNote(palette, saved),
            const SizedBox(height: 10),
            _ruleCard(
              palette,
              saved?.lawVersionLabel ?? result.ruleVersionLabel,
              saved,
            ),
            const SizedBox(height: 10),
            _hoursCard(palette, result),
            const SizedBox(height: 10),
            _basisCard(palette, result),
            const SizedBox(height: 10),
            _amountCard(
              palette: palette,
              title: 'حقوق و مزایا',
              lines: result.earningLines,
              totalLabel: 'جمع کل',
              total: result.grossEarningsRial,
            ),
            const SizedBox(height: 10),
            _amountCard(
              palette: palette,
              title: 'کسورات',
              lines: result.deductionLines,
              totalLabel: 'جمع کسورات',
              total: result.totalDeductionsRial,
              color: palette.danger,
            ),
            const SizedBox(height: 10),
            _employerCard(result),
          ],
        ],
      ),
    );
  }

  Future<void> _addAdjustment(
    BuildContext context,
    WidgetRef ref,
    JalaliMonth month,
    AdjustmentKind kind,
  ) async {
    final bool? saved = await showAdjustmentSheet(
      context,
      month: month,
      kind: kind,
    );
    if (saved != true) return;
    refreshMonthData(ref);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          kind == AdjustmentKind.benefit
              ? 'مزایای ماه اضافه شد. برای اعمال در محاسبه ذخیره‌شده، دوباره محاسبه کنید.'
              : 'کسورات ماه اضافه شد. برای اعمال در محاسبه ذخیره‌شده، دوباره محاسبه کنید.',
        ),
      ),
    );
  }

  Future<void> _deleteAdjustment(
    BuildContext context,
    WidgetRef ref,
    MonthlyAdjustment adjustment,
  ) async {
    final int? id = adjustment.id;
    if (id == null) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف مورد'),
        content: Text('«${adjustment.name}» حذف شود؟'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(repositoryProvider).deleteMonthlyAdjustment(id);
    refreshMonthData(ref);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'مورد حذف شد. برای اعمال در محاسبه ذخیره‌شده، دوباره محاسبه کنید.'),
      ),
    );
  }

  Widget _adjustmentsCard(
    BuildContext context,
    AppPalette palette,
    WidgetRef ref,
    List<MonthlyAdjustment> adjustments,
  ) {
    final List<MonthlyAdjustment> benefits = adjustments
        .where((MonthlyAdjustment a) => a.kind == AdjustmentKind.benefit)
        .toList(growable: false);
    final List<MonthlyAdjustment> deductions = adjustments
        .where((MonthlyAdjustment a) => a.kind == AdjustmentKind.deduction)
        .toList(growable: false);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'مزایا و کسورات این ماه',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            if (benefits.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'مزایا',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: palette.primary,
                ),
              ),
              ...benefits.map(
                (MonthlyAdjustment a) => _adjustmentRow(context, ref, a),
              ),
            ],
            if (deductions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'کسورات',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: palette.danger,
                ),
              ),
              ...deductions.map(
                (MonthlyAdjustment a) => _adjustmentRow(context, ref, a),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'این موارد با ذخیره ماه در محاسبه ثبت می‌شوند. تغییر یا حذف آن‌ها '
              'محاسبه ذخیره‌شده را عوض نمی‌کند تا وقتی دوباره محاسبه و ذخیره شود.',
              style: TextStyle(
                fontSize: 10.5,
                height: 1.7,
                color: palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _adjustmentRow(
    BuildContext context,
    WidgetRef ref,
    MonthlyAdjustment adjustment,
  ) {
    final AppPalette palette = context.palette;
    final List<String> tags = <String>[
      if (adjustment.kind == AdjustmentKind.benefit) ...<String>[
        if (adjustment.insurable) 'مشمول بیمه',
        if (adjustment.taxable) 'مشمول مالیات',
      ],
    ];
    final String note = adjustment.note.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  adjustment.name,
                  style: const TextStyle(fontSize: 12),
                ),
                if (tags.isNotEmpty || note.isNotEmpty)
                  Text(
                    <String>[
                      ...tags,
                      if (note.isNotEmpty) note,
                    ].join(' • '),
                    style: TextStyle(fontSize: 10, color: palette.textMuted),
                  ),
              ],
            ),
          ),
          Text(
            formatRial(adjustment.amountRial),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          IconButton(
            tooltip: 'حذف',
            visualDensity: VisualDensity.compact,
            onPressed: () => _deleteAdjustment(context, ref, adjustment),
            icon: Icon(Icons.delete_outline, size: 18, color: palette.danger),
          ),
        ],
      ),
    );
  }

  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    JalaliMonth month,
    MonthlyCalc? existing,
  ) async {
    if (existing != null) {
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('ذخیره دوباره ماه'),
          content: const Text(
            'برای این ماه یک محاسبه ذخیره‌شده وجود دارد. '
            'با ذخیره دوباره، مقادیر قبلی جایگزین می‌شوند. ادامه می‌دهید؟',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('ذخیره'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await ref.read(monthPayrollServiceProvider).calculateAndSave(month);
    if (!context.mounted) return;
    refreshMonthData(ref);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('محاسبه ${month.label} ذخیره شد.')),
    );
  }

  Widget _netCard(AppPalette palette, PayrollResult result) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[palette.primary, palette.brandGradientEnd],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'خالص پرداختی این ماه',
            style: TextStyle(
              fontSize: 12,
              color: palette.onBrand.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formatRial(result.netPayRial),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: palette.onBrand,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${formatNumber(result.netPayRial / 10)} تومان',
            style: TextStyle(
              fontSize: 12,
              color: palette.onBrand.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  Widget _savedNote(AppPalette palette, MonthlyCalc calc) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: palette.primarySoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.verified_outlined, size: 18, color: palette.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'ذخیره‌شده در ${formatDateTime(calc.computedAt)}. '
              'این اعداد با تغییر قوانین بعدی تغییر نمی‌کنند.',
              style: const TextStyle(fontSize: 11, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ruleCard(AppPalette palette, String label, MonthlyCalc? saved) {
    return Card(
      child: ListTile(
        leading: Icon(Icons.gavel_outlined, color: palette.primary),
        title: Text('نسخه قوانین: $label',
            style: const TextStyle(fontSize: 13)),
        subtitle: Text(
          saved == null
              ? 'پیش‌نمایش؛ برای تثبیت اعداد، نتیجه را ذخیره کنید.'
              : 'قوانین استفاده‌شده در این محاسبه',
          style: TextStyle(fontSize: 10.5, color: palette.textMuted),
        ),
      ),
    );
  }

  Widget _hoursCard(AppPalette palette, PayrollResult result) {
    final List<List<String>> items = <List<String>>[
      <String>['روز کارکرد', toPersianDigits(result.workedDays)],
      <String>['ساعت عادی', formatHours(result.regularHours)],
      <String>['اضافه‌کاری', formatMinutes(result.overtimeMinutes)],
      <String>['شب‌کاری', formatHours(result.nightHours)],
      <String>['ماموریت', toPersianDigits(result.missionDays)],
      <String>['مرخصی', toPersianDigits(result.paidLeaveDays)],
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 8,
          runSpacing: 12,
          children: items
              .map(
                (List<String> item) => SizedBox(
                  width: 96,
                  child: Column(
                    children: <Widget>[
                      Text(
                        item[1],
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.primary,
                        ),
                      ),
                      Text(
                        item[0],
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }

  /// Both overtime rules side by side; the payroll uses the selected one.
  Widget _basisCard(AppPalette palette, PayrollResult result) {
    final bool monthly = result.overtimeBasis == 'monthly';
    Widget item(String label, int minutes, bool selected) => Expanded(
          child: Column(
            children: <Widget>[
              Text(
                formatMinutes(minutes),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? palette.primary : palette.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                selected ? '$label (مبنای محاسبه)' : label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: palette.textMuted),
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'اضافه‌کاری بر دو مبنا',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                item('مبنای روزانه', result.dailyBasisOvertimeMinutes,
                    !monthly),
                item('مبنای ماهانه', result.monthlyBasisOvertimeMinutes,
                    monthly),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'نحوه محاسبه اضافه‌کاری: '
              '${overtimeModeLabel(result.overtimeMode)}',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountCard({
    required AppPalette palette,
    required String title,
    required List<PayrollLine> lines,
    required String totalLabel,
    required int total,
    Color? color,
  }) {
    final Color totalColor = color ?? palette.success;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  formatRial(total),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: totalColor,
                  ),
                ),
              ],
            ),
            const Divider(height: 18),
            if (lines.isEmpty)
              Text(
                'موردی ثبت نشده',
                style: TextStyle(fontSize: 11, color: palette.textMuted),
              )
            else
              ...lines.map(
                (PayrollLine line) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          line.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(
                        formatRial(line.amountRial),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _employerCard(PayrollResult result) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'اطلاعات بیمه',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            _insuranceRow('مبنای بیمه', result.insuranceBaseRial),
            _insuranceRow('سهم کارگر', result.insuranceEmployeeRial),
            _insuranceRow('سهم کارفرما', result.insuranceEmployerRial),
            _insuranceRow('درآمد مشمول مالیات', result.taxableIncomeRial),
          ],
        ),
      ),
    );
  }

  Widget _insuranceRow(String label, int value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 11.5)),
          ),
          Text(
            formatRial(value),
            style: const TextStyle(fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
