import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:persian_datetime_picker/persian_datetime_picker.dart';

import '../../core/format.dart';
import '../../models/jalali_month.dart';
import '../../models/law_parameters.dart';
import '../../models/law_version.dart';
import '../../providers/app_providers.dart';
import '../../services/law_version_service.dart';
import '../theme.dart';
import '../widgets/number_input_formatter.dart';
import '../widgets/page_body.dart';

/// Rule versions with effective dates and full change history.
///
/// Editing always inserts a new version; an old version is never modified.
class RulesScreen extends ConsumerWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LawVersion>> async = ref.watch(lawVersionsProvider);
    final List<LawVersion> versions = async.asData?.value ?? <LawVersion>[];

    return Scaffold(
      appBar: AppBar(title: const Text('قوانین محاسبه')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            _openEditor(context, base: versions.isEmpty ? null : versions.first),
        icon: const Icon(Icons.add),
        label: const Text('نسخه جدید'),
      ),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 90),
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.palette.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'هر ویرایش، یک نسخه جدید می‌سازد. محاسبه‌های ذخیره‌شده ماه‌های قبل '
                'با تغییر قوانین عوض نمی‌شوند.',
                style: TextStyle(fontSize: 11.5, height: 1.7),
              ),
            ),
            const SizedBox(height: 12),
            if (async.isLoading && versions.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ...versions.map(
                (LawVersion version) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _VersionCard(
                    version: version,
                    onTap: () => _showDetails(context, ref, version),
                    onEdit: () => _openEditor(context, editing: version),
                    onDelete: () => _delete(context, ref, version),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditor(
    BuildContext context, {
    LawVersion? base,
    LawVersion? editing,
  }) async {
    final LawVersion? seed = editing ?? base;
    final String? message = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (BuildContext context) => LawRulesEditorScreen(
          base: base,
          editing: editing,
          seed: seed,
        ),
      ),
    );
    if (message == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Deletes a version. A version that a saved month uses is locked.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    LawVersion version,
  ) async {
    final int? id = version.id;
    if (id == null) return;
    final LawVersionService service = ref.read(lawVersionServiceProvider);

    if (await service.isReferenced(id)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(LawVersionInUseException.message)),
      );
      return;
    }
    if (!context.mounted) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('حذف نسخه قوانین'),
        content: Text(
          'نسخه «${version.label}» حذف شود؟ این کار قابل بازگشت نیست.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await service.delete(id);
    } on LawVersionInUseException catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(LawVersionInUseException.message)));
      return;
    }
    ref.invalidate(lawVersionsProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('نسخه قوانین حذف شد.')),
    );
  }

  void _showDetails(
      BuildContext context, WidgetRef ref, LawVersion version) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final LawParameters p = version.parameters;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  version.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'اعمال از ${version.effectiveFromLabel} • '
                  'ثبت ${formatDateTime(version.createdAt)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: sheetContext.palette.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                _row('حقوق پایه', formatRial(p.baseMonthlySalaryRial)),
                _row('حق مسکن', formatRial(p.housingAllowanceRial)),
                _row('بن خواربار', formatRial(p.foodAllowanceRial)),
                _row('مقسوم علیه روزانه', toPersianDigits(p.dailyDivisor)),
                _row('ساعت روزانه', formatHours(p.standardDailyHours)),
                _row('ضریب اضافه‌کاری', formatNumber(p.overtimeMultiplier)),
                _row('فوق‌العاده شب‌کاری (قدیمی)',
                    formatPercent(p.nightShiftExtraRate)),
                _row('نوبت‌کاری', p.shiftWorkEnabled ? 'فعال' : 'غیرفعال'),
                if (p.shiftWorkEnabled) ...<Widget>[
                  _row('نوبت‌کاری صبح‌کاری',
                      formatPercent(p.shiftWorkMorningRate)),
                  _row('نوبت‌کاری عصرکاری',
                      formatPercent(p.shiftWorkEveningRate)),
                  _row('نوبت‌کاری شب‌کاری',
                      formatPercent(p.shiftWorkNightRate)),
                ],
                _row('فوق‌العاده تعطیل', formatPercent(p.holidayExtraRate)),
                _row('بیمه کارگر', formatPercent(p.employeeInsuranceRate)),
                _row('بیمه کارفرما', formatPercent(p.employerInsuranceRate)),
                _row('معافیت مالیاتی',
                    formatRial(p.taxExemptionMonthlyRial)),
                _row('ماموریت روزانه',
                    formatRial(p.missionAllowancePerDayRial)),
                if (p.marriageAllowanceRial > 0)
                  _row('حق تاهل', formatRial(p.marriageAllowanceRial)),
                if (p.fixedBenefit1AmountRial > 0 &&
                    p.fixedBenefit1Name.trim().isNotEmpty)
                  _row(p.fixedBenefit1Name,
                      formatRial(p.fixedBenefit1AmountRial)),
                if (p.fixedBenefit2AmountRial > 0 &&
                    p.fixedBenefit2Name.trim().isNotEmpty)
                  _row(p.fixedBenefit2Name,
                      formatRial(p.fixedBenefit2AmountRial)),
                _row('مرخصی سالانه',
                    '${toPersianDigits(p.paidLeaveDaysPerYear)} روز'),
                _row('سابقه', '${toPersianDigits(p.seniorityYears)} سال'),
                const SizedBox(height: 8),
                const Text(
                  'پله‌های مالیات',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                ...p.taxBrackets.map(
                  (TaxBracket b) => _row(
                    b.upToRial == null
                        ? 'بیش از پله قبل'
                        : 'تا ${formatRial(b.upToRial!)}',
                    formatPercent(b.rate),
                  ),
                ),
                if (version.note.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    version.note,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: sheetContext.palette.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _openEditor(context, base: version);
                  },
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: const Text('ساخت نسخه جدید از این'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.version,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final LawVersion version;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      version.label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'ویرایش',
                    visualDensity: VisualDensity.compact,
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: context.palette.danger,
                    ),
                  ),
                ],
              ),
              Text(
                'اعمال از ${version.effectiveFromLabel}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: context.palette.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: <Widget>[
                  Text(
                    'پایه: ${formatRial(version.parameters.baseMonthlySalaryRial)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: context.palette.textMuted,
                    ),
                  ),
                  Text(
                    'اضافه‌کاری: ×${formatNumber(version.parameters.overtimeMultiplier)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: context.palette.textMuted,
                    ),
                  ),
                  Text(
                    'بیمه: ${formatPercent(version.parameters.employeeInsuranceRate)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: context.palette.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full editor.
///
/// `editing == null` creates a new version. With `editing` set, the version is
/// changed in place when no saved month uses it; otherwise a new row is added
/// and the old row stays untouched.
class LawRulesEditorScreen extends ConsumerStatefulWidget {
  const LawRulesEditorScreen({
    super.key,
    this.base,
    this.editing,
    this.seed,
  });

  /// Values to copy from when creating a new version.
  final LawVersion? base;

  /// The version being edited, or null for a new version.
  final LawVersion? editing;

  /// Prefill source; usually [editing], otherwise [base].
  final LawVersion? seed;

  @override
  ConsumerState<LawRulesEditorScreen> createState() =>
      _LawRulesEditorScreenState();
}

class _LawRulesEditorScreenState extends ConsumerState<LawRulesEditorScreen> {
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  final TextEditingController _label = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _marriageAmount = TextEditingController();
  final TextEditingController _fixedBenefit1Name = TextEditingController();
  final TextEditingController _fixedBenefit1Amount = TextEditingController();
  final TextEditingController _fixedBenefit2Name = TextEditingController();
  final TextEditingController _fixedBenefit2Amount = TextEditingController();
  final TextEditingController _shiftMorningRate = TextEditingController();
  final TextEditingController _shiftEveningRate = TextEditingController();
  final TextEditingController _shiftNightRate = TextEditingController();

  late LawParameters _parameters;
  late List<TaxBracket> _brackets;
  late DateTime _effectiveFrom;
  bool _marriageInsurable = true;
  bool _marriageTaxable = true;
  bool _fixedBenefit1Insurable = true;
  bool _fixedBenefit1Taxable = true;
  bool _fixedBenefit2Insurable = false;
  bool _fixedBenefit2Taxable = true;
  bool _shiftWorkEnabled = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final LawVersion? seed = widget.seed ?? widget.editing ?? widget.base;
    _parameters = seed?.parameters ?? LawParameters.initial();
    _brackets = List<TaxBracket>.from(_parameters.taxBrackets);
    _effectiveFrom = widget.editing?.effectiveFrom ?? DateTime.now();
    _label.text = widget.editing?.label ??
        (seed == null
            ? 'قوانین ${JalaliMonth.current().year}'
            : '${seed.label} (ویرایش)');
    _note.text = widget.editing?.note ?? '';
    _marriageAmount.text = formatNumber(_parameters.marriageAllowanceRial);
    _marriageInsurable = _parameters.marriageAllowanceInsurable;
    _marriageTaxable = _parameters.marriageAllowanceTaxable;
    _fixedBenefit1Name.text = _parameters.fixedBenefit1Name;
    _fixedBenefit1Amount.text =
        formatNumber(_parameters.fixedBenefit1AmountRial);
    _fixedBenefit1Insurable = _parameters.fixedBenefit1Insurable;
    _fixedBenefit1Taxable = _parameters.fixedBenefit1Taxable;
    _fixedBenefit2Name.text = _parameters.fixedBenefit2Name;
    _fixedBenefit2Amount.text =
        formatNumber(_parameters.fixedBenefit2AmountRial);
    _fixedBenefit2Insurable = _parameters.fixedBenefit2Insurable;
    _fixedBenefit2Taxable = _parameters.fixedBenefit2Taxable;
    _shiftWorkEnabled = _parameters.shiftWorkEnabled;
    _shiftMorningRate.text =
        formatNumber(_parameters.shiftWorkMorningRate * 100, decimals: 2);
    _shiftEveningRate.text =
        formatNumber(_parameters.shiftWorkEveningRate * 100, decimals: 2);
    _shiftNightRate.text =
        formatNumber(_parameters.shiftWorkNightRate * 100, decimals: 2);
    for (final ParamField field in LawParameters.editableFields) {
      _controllers[field.key] = TextEditingController(
        text: _fieldText(field, _parameters.readScalar(field.key)),
      );
    }
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _controllers.values) {
      controller.dispose();
    }
    _label.dispose();
    _note.dispose();
    _marriageAmount.dispose();
    _fixedBenefit1Name.dispose();
    _fixedBenefit1Amount.dispose();
    _fixedBenefit2Name.dispose();
    _fixedBenefit2Amount.dispose();
    _shiftMorningRate.dispose();
    _shiftEveningRate.dispose();
    _shiftNightRate.dispose();
    super.dispose();
  }

  String _fieldText(ParamField field, num value) {
    switch (field.kind) {
      case ParamKind.money:
      case ParamKind.integer:
        return formatNumber(value.round());
      case ParamKind.percent:
        return formatNumber(value.toDouble() * 100, decimals: 2);
      case ParamKind.factor:
      case ParamKind.hours:
        return formatNumber(value.toDouble(), decimals: 2);
    }
  }

  Future<void> _pickEffectiveDate() async {
    final Jalali? picked = await showPersianDatePicker(
      context: context,
      initialDate: Jalali.fromDateTime(_effectiveFrom),
      firstDate: Jalali(1390, 1),
      lastDate: Jalali(1450, 12),
    );
    if (picked == null) return;
    setState(() => _effectiveFrom = picked.toDateTime());
  }

  Future<void> _save() async {
    LawParameters params = _parameters;
    for (final ParamField field in LawParameters.editableFields) {
      final double raw = parseDecimal(_controllers[field.key]?.text ?? '');
      final num value =
          field.kind == ParamKind.percent ? raw / 100 : raw;
      params = params.withScalar(field.key, value);
    }
    params = params.copyWith(taxBrackets: List<TaxBracket>.from(_brackets));
    params = params.copyWith(
      shiftWorkEnabled: _shiftWorkEnabled,
      shiftWorkMorningRate: parseDecimal(_shiftMorningRate.text) / 100,
      shiftWorkEveningRate: parseDecimal(_shiftEveningRate.text) / 100,
      shiftWorkNightRate: parseDecimal(_shiftNightRate.text) / 100,
      marriageAllowanceRial:
          parseInteger(_marriageAmount.text).clamp(0, 1000000000000),
      marriageAllowanceInsurable: _marriageInsurable,
      marriageAllowanceTaxable: _marriageTaxable,
      fixedBenefit1Name: _fixedBenefit1Name.text.trim(),
      fixedBenefit1AmountRial:
          parseInteger(_fixedBenefit1Amount.text).clamp(0, 1000000000000),
      fixedBenefit1Insurable: _fixedBenefit1Insurable,
      fixedBenefit1Taxable: _fixedBenefit1Taxable,
      fixedBenefit2Name: _fixedBenefit2Name.text.trim(),
      fixedBenefit2AmountRial:
          parseInteger(_fixedBenefit2Amount.text).clamp(0, 1000000000000),
      fixedBenefit2Insurable: _fixedBenefit2Insurable,
      fixedBenefit2Taxable: _fixedBenefit2Taxable,
    );

    final List<String> errors = params.validate();
    if (_label.text.trim().isEmpty) errors.add('نام نسخه را وارد کنید.');
    if (errors.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errors.join(' '))),
      );
      return;
    }

    setState(() => _saving = true);
    final LawVersionEditResult result =
        await ref.read(lawVersionServiceProvider).save(
              LawVersion(
                id: widget.editing?.id,
                label: _label.text.trim(),
                effectiveFrom: _effectiveFrom,
                parameters: params,
                note: _note.text.trim(),
                createdAt: widget.editing?.createdAt ?? DateTime.now(),
              ),
            );
    if (!mounted) return;
    refreshAllData(ref);
    final bool copiedBecauseUsed =
        widget.editing != null && result.createdNewVersion;
    Navigator.of(context).pop(
      copiedBecauseUsed
          ? 'این نسخه در محاسبات قبلی استفاده شده؛ تغییرات به‌صورت نسخه جدید ذخیره می‌شود.'
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.editing == null ? 'نسخه جدید قوانین' : 'ویرایش نسخه قوانین',
        ),
      ),
      body: PageBody(
        maxWidth: 760,
        child: ListView(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.palette.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'شماره‌های ذخیره‌شده ماه‌های قبل تغییر نمی‌کنند. اگر این نسخه '
                'در یک محاسبه ذخیره‌شده استفاده شده باشد، تغییرات به‌صورت یک '
                'نسخه جدید ذخیره می‌شود.',
                style: TextStyle(fontSize: 11.5, height: 1.7),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'نام نسخه'),
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _pickEffectiveDate,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'اعمال از تاریخ'),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(formatDateLong(_effectiveFrom)),
                    Icon(Icons.event,
                        size: 16, color: context.palette.primary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'پارامترها',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...LawParameters.editableFields.map(_fieldWidget),
            const SizedBox(height: 10),
            const Text(
              'نوبت‌کاری',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'درصد فوق‌العاده نسبت به دستمزد ساعتی محاسبه می‌شود؛ '
              'مانند روش شب‌کاری قدیمی.',
              style: TextStyle(fontSize: 10.5),
            ),
            CheckboxListTile(
              value: _shiftWorkEnabled,
              onChanged: (bool? value) =>
                  setState(() => _shiftWorkEnabled = value ?? false),
              title: const Text('فعال بودن نوبت‌کاری',
                  style: TextStyle(fontSize: 12.5)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_shiftWorkEnabled) ...<Widget>[
              _shiftRateField(
                _shiftMorningRate,
                'فوق‌العاده نوبت‌کاری صبح‌کاری',
              ),
              _shiftRateField(
                _shiftEveningRate,
                'فوق‌العاده نوبت‌کاری عصرکاری',
              ),
              _shiftRateField(
                _shiftNightRate,
                'فوق‌العاده نوبت‌کاری شب‌کاری',
              ),
            ],
            const SizedBox(height: 6),
            const Text(
              'فوق‌العاده شب‌کاری قدیمی برای نسخه‌های قبلی حفظ می‌شود و در '
              'این بخش قابل ویرایش نیست.',
              style: TextStyle(fontSize: 10.5),
            ),
            const SizedBox(height: 14),
            const Text(
              'حق تاهل',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _marriageAmount,
              keyboardType: TextInputType.number,
              inputFormatters: const <TextInputFormatter>[
                ThousandsInputFormatter(),
              ],
              decoration: const InputDecoration(
                labelText: 'مبلغ حق تاهل',
                suffixText: 'ریال',
                helperText: 'فقط وقتی در تنظیمات «متأهل» روشن باشد پرداخت می‌شود',
              ),
            ),
            CheckboxListTile(
              value: _marriageInsurable,
              onChanged: (bool? value) =>
                  setState(() => _marriageInsurable = value ?? false),
              title: const Text('مشمول بیمه', style: TextStyle(fontSize: 12)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
            CheckboxListTile(
              value: _marriageTaxable,
              onChanged: (bool? value) =>
                  setState(() => _marriageTaxable = value ?? false),
              title: const Text('مشمول مالیات', style: TextStyle(fontSize: 12)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const SizedBox(height: 14),
            const Text(
              'مزایای ثابت',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'اگر نام خالی یا مبلغ صفر باشد، این مزایا پرداخت و در گزارش‌ها نمایش داده نمی‌شود.',
              style: TextStyle(fontSize: 10.5),
            ),
            const SizedBox(height: 8),
            _fixedBenefitCard(
              title: 'مزایای ثابت ۱',
              nameController: _fixedBenefit1Name,
              amountController: _fixedBenefit1Amount,
              insurable: _fixedBenefit1Insurable,
              taxable: _fixedBenefit1Taxable,
              onInsurable: (bool value) =>
                  setState(() => _fixedBenefit1Insurable = value),
              onTaxable: (bool value) =>
                  setState(() => _fixedBenefit1Taxable = value),
            ),
            _fixedBenefitCard(
              title: 'مزایای ثابت ۲',
              nameController: _fixedBenefit2Name,
              amountController: _fixedBenefit2Amount,
              insurable: _fixedBenefit2Insurable,
              taxable: _fixedBenefit2Taxable,
              onInsurable: (bool value) =>
                  setState(() => _fixedBenefit2Insurable = value),
              onTaxable: (bool value) =>
                  setState(() => _fixedBenefit2Taxable = value),
            ),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    title: const Text(
                      'پله‌های مالیات',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'پله آخر بدون سقف است',
                      style: TextStyle(fontSize: 10.5),
                    ),
                    trailing: TextButton.icon(
                      onPressed: _addBracket,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('پله'),
                    ),
                  ),
                  const Divider(height: 1),
                  ..._brackets.asMap().entries.map(
                        (MapEntry<int, TaxBracket> entry) => ListTile(
                          dense: true,
                          title: Text(
                            entry.value.upToRial == null
                                ? 'بدون سقف'
                                : 'تا ${formatRial(entry.value.upToRial!)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          subtitle: Text(
                            formatPercent(entry.value.rate),
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => _editBracket(entry.key),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 18),
                                color: context.palette.danger,
                                onPressed: _brackets.length <= 1
                                    ? null
                                    : () => setState(
                                          () => _brackets.removeAt(entry.key),
                                        ),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'یادداشت این نسخه'),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'در حال ذخیره...' : 'ذخیره نسخه جدید'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _fixedBenefitCard({
    required String title,
    required TextEditingController nameController,
    required TextEditingController amountController,
    required bool insurable,
    required bool taxable,
    required void Function(bool) onInsurable,
    required void Function(bool) onTaxable,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'نام مزایا'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amountController,
              keyboardType: TextInputType.number,
              inputFormatters: const <TextInputFormatter>[
                ThousandsInputFormatter(),
              ],
              decoration: const InputDecoration(
                labelText: 'مبلغ',
                suffixText: 'ریال',
              ),
            ),
            CheckboxListTile(
              value: insurable,
              onChanged: (bool? value) => onInsurable(value ?? false),
              title: const Text('مشمول بیمه', style: TextStyle(fontSize: 12)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
            CheckboxListTile(
              value: taxable,
              onChanged: (bool? value) => onTaxable(value ?? false),
              title: const Text('مشمول مالیات', style: TextStyle(fontSize: 12)),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
      ),
    );
  }

  Widget _shiftRateField(TextEditingController controller, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: const <TextInputFormatter>[
          ThousandsInputFormatter(decimals: 2),
        ],
        decoration: InputDecoration(
          labelText: label,
          suffixText: '٪',
        ),
      ),
    );
  }

  Widget _fieldWidget(ParamField field) {
    final bool percent = field.kind == ParamKind.percent;
    final bool fractional = percent ||
        field.kind == ParamKind.factor ||
        field.kind == ParamKind.hours;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _controllers[field.key],
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          ThousandsInputFormatter(decimals: fractional ? 2 : 0),
        ],
        decoration: InputDecoration(
          labelText: field.label,
          hintText: field.hint,
          suffixText: percent ? '٪' : (field.kind == ParamKind.money ? 'ریال' : null),
        ),
      ),
    );
  }

  Future<void> _addBracket() async {
    final TaxBracket? bracket = await _bracketDialog(null);
    if (bracket == null) return;
    setState(() {
      final int insertAt =
          _brackets.isEmpty ? 0 : _brackets.length - 1;
      _brackets.insert(insertAt, bracket);
    });
  }

  Future<void> _editBracket(int index) async {
    final TaxBracket? bracket = await _bracketDialog(_brackets[index]);
    if (bracket == null) return;
    setState(() => _brackets[index] = bracket);
  }

  Future<TaxBracket?> _bracketDialog(TaxBracket? current) async {
    final bool isLast = current?.upToRial == null;
    final TextEditingController upTo = TextEditingController(
      text: current?.upToRial == null
          ? ''
          : formatNumber(current!.upToRial!),
    );
    final TextEditingController rate = TextEditingController(
      text: current == null
          ? ''
          : formatNumber(current.rate * 100, decimals: 2),
    );
    final TaxBracket? result = await showDialog<TaxBracket>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(current == null ? 'افزودن پله مالیات' : 'ویرایش پله'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!isLast)
              TextField(
                controller: upTo,
                keyboardType: TextInputType.number,
                inputFormatters: const <TextInputFormatter>[
                  ThousandsInputFormatter(),
                ],
                decoration: const InputDecoration(
                  labelText: 'سقف این پله (ریال)',
                  hintText: 'مثلاً 400000000',
                ),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: rate,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: const <TextInputFormatter>[
                ThousandsInputFormatter(decimals: 2),
              ],
              decoration: const InputDecoration(labelText: 'نرخ (درصد)'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final double percent = parseDecimal(rate.text);
              final int? upToValue =
                  isLast ? null : parseInteger(upTo.text);
              Navigator.of(context).pop(
                TaxBracket(
                  upToRial: upToValue,
                  rate: percent / 100,
                ),
              );
            },
            child: const Text('تایید'),
          ),
        ],
      ),
    );
    return result;
  }
}
