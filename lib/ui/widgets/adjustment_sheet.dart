import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../models/jalali_month.dart';
import '../../models/monthly_adjustment.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import 'number_input_formatter.dart';

/// Opens the sheet that adds a custom benefit or deduction to one month.
/// Resolves to true when an entry was saved.
Future<bool?> showAdjustmentSheet(
  BuildContext context, {
  required JalaliMonth month,
  required AdjustmentKind kind,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
      ),
      child: _AdjustmentForm(month: month, kind: kind),
    ),
  );
}

class _AdjustmentForm extends ConsumerStatefulWidget {
  const _AdjustmentForm({required this.month, required this.kind});

  final JalaliMonth month;
  final AdjustmentKind kind;

  @override
  ConsumerState<_AdjustmentForm> createState() => _AdjustmentFormState();
}

class _AdjustmentFormState extends ConsumerState<_AdjustmentForm> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  bool _insurable = true;
  bool _taxable = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String name = _name.text.trim();
    final int amount = parseIntegerOrNull(_amount.text) ?? 0;
    if (name.isEmpty) {
      setState(() => _error = 'نام را وارد کنید.');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'مبلغ باید بزرگ‌تر از صفر باشد.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final bool benefit = widget.kind == AdjustmentKind.benefit;
    await ref.read(repositoryProvider).insertMonthlyAdjustment(
          MonthlyAdjustment(
            yearMonth: widget.month.key,
            kind: widget.kind,
            name: name,
            amountRial: amount,
            insurable: benefit ? _insurable : false,
            taxable: benefit ? _taxable : false,
            note: _note.text.trim(),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final bool benefit = widget.kind == AdjustmentKind.benefit;
    final AppPalette palette = context.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            benefit ? 'افزودن مزایای ماه' : 'افزودن کسورات ماه',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.month.label} — این مورد فقط برای همین ماه ثبت می‌شود.',
            style: TextStyle(fontSize: 10.5, color: palette.textMuted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'نام'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: const <TextInputFormatter>[
              ThousandsInputFormatter(),
            ],
            decoration: const InputDecoration(
              labelText: 'مبلغ',
              suffixText: 'ریال',
            ),
          ),
          if (benefit) ...<Widget>[
            CheckboxListTile(
              value: _insurable,
              onChanged: (bool? value) =>
                  setState(() => _insurable = value ?? false),
              title: const Text('مشمول بیمه', style: TextStyle(fontSize: 12.5)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
            CheckboxListTile(
              value: _taxable,
              onChanged: (bool? value) =>
                  setState(() => _taxable = value ?? false),
              title: const Text('مشمول مالیات', style: TextStyle(fontSize: 12.5)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ] else ...<Widget>[
            const SizedBox(height: 8),
            Text(
              'کسورات پس از مالیات از خالص پرداختی کم می‌شود و جزو مبنای '
              'بیمه و مالیات نیست.',
              style: TextStyle(
                fontSize: 10.5,
                height: 1.7,
                color: palette.textMuted,
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'توضیح (اختیاری)'),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(fontSize: 11, color: palette.danger),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.add, size: 18),
            label: Text(_saving ? 'در حال ذخیره...' : 'افزودن'),
          ),
        ],
      ),
    );
  }
}
