import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:persian_datetime_picker/persian_datetime_picker.dart';

import '../../core/format.dart';
import '../../models/jalali_month.dart';
import '../../models/mission.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import '../widgets/number_input_formatter.dart';
import '../widgets/page_body.dart';

/// Mission list and editor.
class MissionsScreen extends ConsumerWidget {
  const MissionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Mission>> async = ref.watch(missionsProvider);
    final List<Mission> missions = async.asData?.value ?? <Mission>[];
    final List<Mission> sorted = List<Mission>.from(missions)
      ..sort((Mission a, Mission b) =>
          b.startDate.compareTo(a.startDate));

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context, null),
        icon: const Icon(Icons.add),
        label: const Text('ماموریت جدید'),
      ),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 90),
          children: <Widget>[
            Text(
              'ماموریت‌های ثبت‌شده',
              style: TextStyle(fontSize: 12, color: context.palette.textMuted),
            ),
            const SizedBox(height: 8),
            if (async.isLoading && missions.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (sorted.isEmpty)
              _emptyCard(context)
            else
              ...sorted.map(
                (Mission mission) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MissionCard(
                    mission: mission,
                    onTap: () => _openEditor(context, mission),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard(BuildContext context) {
    final AppPalette palette = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: <Widget>[
            Icon(Icons.flight_takeoff, size: 34, color: palette.textFaint),
            const SizedBox(height: 10),
            const Text('هنوز ماموریتی ثبت نشده است.'),
            const SizedBox(height: 4),
            Text(
              'کمک‌هزینه ماموریت به‌صورت خودکار در محاسبه ماه لحاظ می‌شود.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: palette.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  void _openEditor(BuildContext context, Mission? mission) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext context) => MissionEditorSheet(mission: mission),
    );
  }
}

class _MissionCard extends StatelessWidget {
  const _MissionCard({required this.mission, required this.onTap});

  final Mission mission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final JalaliMonth month = JalaliMonth.fromDate(mission.startDate);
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
                      mission.destination.isEmpty
                          ? 'بدون مقصد'
                          : mission.destination,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: context.palette.primarySoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${toPersianDigits(mission.days)} روز',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.palette.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${mission.rangeLabel} • ${month.label}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: context.palette.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                mission.allowancePerDayRial == null
                    ? 'کمک‌هزینه: طبق قوانین جاری'
                    : 'کمک‌هزینه روزانه: ${formatRial(mission.allowancePerDayRial!)}',
                style: TextStyle(fontSize: 11, color: context.palette.textMuted),
              ),
              if (mission.note.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  mission.note,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.palette.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class MissionEditorSheet extends ConsumerStatefulWidget {
  const MissionEditorSheet({super.key, this.mission});

  final Mission? mission;

  @override
  ConsumerState<MissionEditorSheet> createState() => _MissionEditorSheetState();
}

class _MissionEditorSheetState extends ConsumerState<MissionEditorSheet> {
  final TextEditingController _destination = TextEditingController();
  final TextEditingController _allowance = TextEditingController();
  final TextEditingController _note = TextEditingController();

  late DateTime _start;
  late DateTime _end;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final Mission? mission = widget.mission;
    _start = mission?.startDate ?? DateTime.now();
    _end = mission?.endDate ?? _start;
    _destination.text = mission?.destination ?? '';
    _allowance.text = mission?.allowancePerDayRial == null
        ? ''
        : formatNumber(mission!.allowancePerDayRial!);
    _note.text = mission?.note ?? '';
  }

  @override
  void dispose() {
    _destination.dispose();
    _allowance.dispose();
    _note.dispose();
    super.dispose();
  }

  int get _days {
    final int diff = _end.difference(_start).inDays + 1;
    return diff < 1 ? 0 : diff;
  }

  Future<void> _pickDate({required bool isStart}) async {
    final DateTime current = isStart ? _start : _end;
    final Jalali? picked = await showPersianDatePicker(
      context: context,
      initialDate: Jalali.fromDateTime(current),
      firstDate: Jalali(1390, 1),
      lastDate: Jalali(1450, 12),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final DateTime value = picked.toDateTime();
      if (isStart) {
        _start = value;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = value.isBefore(_start) ? _start : value;
      }
    });
  }

  Future<void> _save() async {
    if (_destination.text.trim().isEmpty) {
      _showMessage('مقصد ماموریت را وارد کنید.');
      return;
    }
    if (_days <= 0) {
      _showMessage('بازه تاریخ درست نیست.');
      return;
    }
    setState(() => _saving = true);
    final Mission mission = Mission(
      id: widget.mission?.id,
      startDate: _start,
      endDate: _end,
      destination: _destination.text.trim(),
      allowancePerDayRial: _allowance.text.trim().isEmpty
          ? null
          : parseInteger(_allowance.text),
      note: _note.text.trim(),
      createdAt: widget.mission?.createdAt ?? DateTime.now(),
    );
    await ref.read(repositoryProvider).saveMission(mission);
    if (!mounted) return;
    refreshAllData(ref);
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final int? id = widget.mission?.id;
    if (id == null) return;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('حذف ماموریت'),
        content: const Text(
          'این ماموریت و اتصال آن به روزهای کارکرد حذف شود؟',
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
    if (ok != true) return;
    await ref.read(repositoryProvider).deleteMission(id);
    if (!mounted) return;
    refreshAllData(ref);
    Navigator.of(context).pop();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.mission == null
                        ? 'ثبت ماموریت جدید'
                        : 'ویرایش ماموریت',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.mission != null)
                  IconButton(
                    onPressed: _saving ? null : _delete,
                    icon: Icon(Icons.delete_outline,
                        color: context.palette.danger),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _destination,
              decoration: const InputDecoration(labelText: 'مقصد'),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: _dateField(
                    label: 'از تاریخ',
                    date: _start,
                    onTap: () => _pickDate(isStart: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dateField(
                    label: 'تا تاریخ',
                    date: _end,
                    onTap: () => _pickDate(isStart: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'مدت: ${toPersianDigits(_days)} روز',
              style: TextStyle(
                fontSize: 11.5,
                color: context.palette.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _allowance,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: false),
              inputFormatters: const <TextInputFormatter>[
                ThousandsInputFormatter(),
              ],
              decoration: const InputDecoration(
                labelText: 'کمک‌هزینه روزانه (ریال)',
                hintText: 'خالی = مقدار قوانین جاری',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'یادداشت'),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(_saving ? 'در حال ذخیره...' : 'ذخیره ماموریت'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateField({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              formatDate(date),
              style: const TextStyle(fontSize: 13),
            ),
            Icon(Icons.event, size: 16, color: context.palette.primary),
          ],
        ),
      ),
    );
  }
}
