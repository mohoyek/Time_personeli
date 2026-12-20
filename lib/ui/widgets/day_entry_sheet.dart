import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/work_intervals.dart';
import '../../models/app_settings.dart';
import '../../models/mission.dart';
import '../../models/work_day.dart';
import '../../models/work_interval.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import 'number_input_formatter.dart';

/// Opens the daily entry bottom sheet.
///
/// All values are typed in the input fields; there are no preset chips.
Future<void> showDayEntrySheet(BuildContext context, DateTime date) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext context) => DayEntrySheet(date: date),
  );
}

/// Visibility rules for the day sheet rows.
class DaySheetLayout {
  const DaySheetLayout({
    required this.showIntervals,
    required this.showManualHours,
    required this.showShiftSelector,
  });

  factory DaySheetLayout.resolve({
    required bool attendanceMode,
    required bool hasIntervalRows,
    required bool hasManualRow,
    required bool shiftWorkEnabled,
  }) {
    final bool floatingRow =
        hasIntervalRows || (attendanceMode && !hasManualRow);
    return DaySheetLayout(
      showIntervals: floatingRow,
      showManualHours: !floatingRow,
      showShiftSelector: shiftWorkEnabled,
    );
  }

  /// Intervals, break and add-interval button are shown.
  final bool showIntervals;

  /// «ساعت عادی» and «اضافه‌کاری (دقیقه)» fields are shown.
  final bool showManualHours;

  /// The «نوبت‌کاری» selector is shown.
  final bool showShiftSelector;
}

class DayEntrySheet extends ConsumerStatefulWidget {
  const DayEntrySheet({super.key, required this.date});

  final DateTime date;

  @override
  ConsumerState<DayEntrySheet> createState() => _DayEntrySheetState();
}

class _IntervalRow {
  _IntervalRow({this.start, this.end});

  int? start;
  int? end;
}

class _DayEntrySheetState extends ConsumerState<DayEntrySheet> {
  final TextEditingController _regular = TextEditingController();
  final TextEditingController _overtime = TextEditingController();
  final TextEditingController _night = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _break = TextEditingController();

  final List<_IntervalRow> _intervals = <_IntervalRow>[];

  bool _holiday = false;
  LeaveType? _leave;
  int? _missionId;
  ShiftType _shift = ShiftType.none;
  bool _shiftWorkEnabled = false;
  bool _loading = true;
  bool _saving = false;
  bool _hadEntry = false;

  /// True when the loaded row is a manual (hours/overtime) row. A hybrid
  /// month keeps these rows editable even while the app is in floating mode.
  bool _manualRow = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _regular.dispose();
    _overtime.dispose();
    _night.dispose();
    _note.dispose();
    _break.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final WorkDay? day =
        await ref.read(repositoryProvider).workDayOn(widget.date);
    final version = await ref
        .read(repositoryProvider)
        .lawVersionEffectiveAt(widget.date);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _hadEntry = day != null;
      _shiftWorkEnabled = version?.parameters.shiftWorkEnabled ?? false;
      _shift = day?.shiftType ?? ShiftType.none;
      _manualRow = day != null &&
          day.intervals.isEmpty &&
          !(day.clockInMinutes != null && day.clockOutMinutes != null) &&
          (day.regularHours != 0 || day.overtimeMinutes != 0);
      _intervals.clear();
      if (day != null) {
        _regular.text = _hoursText(day.regularHours);
        _overtime.text = _minutesText(day.overtimeMinutes);
        _night.text = _hoursText(day.nightHours);
        _note.text = day.note;
        _holiday = day.isHoliday;
        _leave = day.leaveType;
        _missionId = day.missionId;
        List<WorkInterval> loaded = day.intervals;
        // A pre-migration row without intervals still opens as one interval.
        if (loaded.isEmpty &&
            day.clockInMinutes != null &&
            day.clockOutMinutes != null) {
          loaded = <WorkInterval>[
            WorkInterval(
              workDate: widget.date,
              startMinutes: day.clockInMinutes!,
              endMinutes: day.clockOutMinutes!,
              createdAt: day.updatedAt,
            ),
          ];
        }
        for (final WorkInterval interval in loaded) {
          _intervals.add(
            _IntervalRow(
              start: interval.startMinutes,
              end: interval.endMinutes,
            ),
          );
        }
        _break.text =
            day.breakMinutes == null ? '' : formatNumber(day.breakMinutes!);
      }
    });
  }

  String _hoursText(double value) =>
      value == 0 ? '' : formatNumber(value, decimals: 2);

  String _minutesText(int value) => value == 0 ? '' : formatNumber(value);

  Future<void> _persist(
    WorkDay day,
    List<WorkInterval> intervals,
  ) async {
    setState(() => _saving = true);
    await ref
        .read(repositoryProvider)
        .saveWorkDayWithIntervals(day, intervals);
    if (!mounted) return;
    refreshMonthData(ref);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${formatDate(widget.date)} ذخیره شد.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Opens a time picker for one interval endpoint and stores minutes from
  /// midnight.
  Future<void> _pickIntervalTime(
    int index, {
    required bool isStart,
  }) async {
    final DateTime now = DateTime.now();
    final int current = (isStart ? _intervals[index].start : _intervals[index].end) ??
        (now.hour * 60 + now.minute);
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: isStart ? 'ساعت شروع بازه' : 'ساعت پایان بازه',
    );
    if (picked == null || !mounted) return;
    setState(() {
      final int value = picked.hour * 60 + picked.minute;
      if (isStart) {
        _intervals[index].start = value;
      } else {
        _intervals[index].end = value;
      }
    });
  }

  void _setIntervalNow(int index, {required bool isStart}) {
    final DateTime now = DateTime.now();
    final int value = now.hour * 60 + now.minute;
    setState(() {
      if (isStart) {
        _intervals[index].start = value;
      } else {
        _intervals[index].end = value;
      }
    });
  }

  void _addInterval() {
    setState(() => _intervals.add(_IntervalRow()));
  }

  void _removeInterval(int index) {
    setState(() => _intervals.removeAt(index));
  }

  List<IntervalDraft> _drafts() => <IntervalDraft>[
        for (final _IntervalRow row in _intervals)
          IntervalDraft(
            startMinutes: row.start,
            endMinutes: row.end,
          ),
      ];

  Future<void> _saveForm() async {
    if (_saving || _loading) return;
    final AppSettings settings = ref.read(settingsProvider);
    final bool attendanceMode = settings.usesAttendance;
    final bool hasRows = _intervals.isNotEmpty;
    final List<IntervalDraft> drafts = _drafts();
    if (hasRows) {
      final String? error = validateIntervalDrafts(drafts);
      if (error != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error)),
        );
        return;
      }
    }
    final bool floatingRow = hasRows || (attendanceMode && !_manualRow);
    final DateTime now = DateTime.now();
    final List<WorkInterval> intervals = floatingRow
        ? <WorkInterval>[
            for (final IntervalDraft draft in drafts)
              WorkInterval(
                workDate: widget.date,
                startMinutes: draft.startMinutes!,
                endMinutes: draft.endMinutes!,
                createdAt: now,
              ),
          ]
        : <WorkInterval>[];
    final WorkDay day = WorkDay(
      date: widget.date,
      regularHours: floatingRow ? 0 : parseDecimal(_regular.text),
      overtimeMinutes: floatingRow ? 0 : parseInteger(_overtime.text),
      nightHours: parseDecimal(_night.text),
      isHoliday: _holiday,
      leaveType: _leave,
      missionId: _missionId,
      note: _note.text.trim(),
      breakMinutes: (floatingRow || attendanceMode) &&
              _break.text.trim().isNotEmpty
          ? parseInteger(_break.text)
          : null,
      shiftType: _shift == ShiftType.none ? null : _shift,
      intervals: intervals,
      updatedAt: now,
    );
    if (day.isEmptyEntry) {
      await _delete(confirm: false);
      return;
    }
    await _persist(day, intervals);
  }

  Future<void> _delete({bool confirm = true}) async {
    if (confirm) {
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('حذف کارکرد روز'),
          content: Text('کارکرد ${formatDateLong(widget.date)} حذف شود؟'),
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
    }
    await ref.read(repositoryProvider).deleteWorkDay(widget.date);
    if (!mounted) return;
    refreshMonthData(ref);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final List<Mission> missions =
        ref.watch(monthMissionsProvider).asData?.value ?? <Mission>[];
    final AppSettings settings = ref.watch(settingsProvider);
    final bool attendanceMode = settings.usesAttendance;
    final bool hasIntervalRows = _intervals.isNotEmpty;
    // Floating/attendance days never show the manual numeric row. A loaded
    // manual row in a hybrid month stays manual, so mixed months still work.
    final DaySheetLayout layout = DaySheetLayout.resolve(
      attendanceMode: attendanceMode,
      hasIntervalRows: hasIntervalRows,
      hasManualRow: _manualRow,
      shiftWorkEnabled: _shiftWorkEnabled,
    );
    final bool showIntervalBlock = layout.showIntervals;
    final bool showHours = layout.showManualHours;
    final int effectiveBreak = _break.text.trim().isEmpty
        ? settings.defaultBreakMinutes
        : parseInteger(_break.text);
    final List<IntervalDraft> drafts = _drafts();
    final String? intervalError =
        hasIntervalRows ? validateIntervalDrafts(drafts) : null;
    final int previewMinutes =
        totalDraftWorkedMinutes(drafts, breakMinutes: effectiveBreak);
    final bool overnight = hasOvernightDraft(drafts);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: _loading
            ? const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              formatDateLong(widget.date),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${formatWeekday(widget.date)} • ${formatDate(widget.date)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_hadEntry)
                        IconButton(
                          tooltip: 'حذف',
                          onPressed: _saving ? null : _delete,
                          icon: Icon(Icons.delete_outline,
                              color: palette.danger),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (showIntervalBlock) ...<Widget>[
                    _intervalBlock(
                      palette,
                      settings,
                      attendanceMode,
                      drafts,
                      intervalError,
                      previewMinutes,
                      overnight,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (showHours) ...<Widget>[
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _hoursField(
                            controller: _regular,
                            label: 'ساعت عادی',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _minutesField(
                            controller: _overtime,
                            label: 'اضافه‌کاری (دقیقه)',
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (layout.showShiftSelector) ...<Widget>[
                    const SizedBox(height: 10),
                    _shiftSelector(),
                  ],
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('روز تعطیل', style: TextStyle(fontSize: 14)),
                    subtitle: const Text(
                      'تعطیل رسمی یا روز تعطیل هفتگی',
                      style: TextStyle(fontSize: 11),
                    ),
                    value: _holiday,
                    onChanged: (bool value) => setState(() => _holiday = value),
                  ),
                  const SizedBox(height: 4),
                  DropdownButtonFormField<LeaveType?>(
                    value: _leave,
                    decoration: const InputDecoration(labelText: 'مرخصی'),
                    items: <DropdownMenuItem<LeaveType?>>[
                      const DropdownMenuItem<LeaveType?>(
                        child: Text('بدون مرخصی'),
                      ),
                      ...LeaveType.values.map(
                        (LeaveType type) => DropdownMenuItem<LeaveType?>(
                          value: type,
                          child: Text(leaveTypeLabel(type)),
                        ),
                      ),
                    ],
                    onChanged: (LeaveType? value) =>
                        setState(() => _leave = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    value: _missionId,
                    decoration: const InputDecoration(labelText: 'ماموریت'),
                    items: <DropdownMenuItem<int?>>[
                      const DropdownMenuItem<int?>(
                        child: Text('بدون ماموریت'),
                      ),
                      ...missions.map(
                        (Mission mission) => DropdownMenuItem<int?>(
                          value: mission.id,
                          child: Text(
                            '${mission.destination} (${formatDate(mission.startDate)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (int? value) =>
                        setState(() => _missionId = value),
                  ),
                  if (_leave != null && _missionId != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'این روز ماموریت است؛ مرخصی در محاسبه اثر ندارد.',
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.noticeText,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _note,
                    decoration: const InputDecoration(labelText: 'یادداشت'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _saving ? null : _saveForm,
                    icon: const Icon(Icons.check),
                    label: Text(_saving ? 'در حال ذخیره...' : 'ذخیره'),
                  ),
                ],
              ),
      ),
    );
  }

  /// Floating-mode interval editor (Section 3).
  Widget _intervalBlock(
    AppPalette palette,
    AppSettings settings,
    bool attendanceMode,
    List<IntervalDraft> drafts,
    String? error,
    int previewMinutes,
    bool overnight,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text(
          'بازه‌های کارکرد',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        if (_intervals.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              attendanceMode
                  ? 'برای ثبت شناور، بازه اضافه کنید.'
                  : 'برای این روز بازه‌ای ثبت نشده است.',
              style: TextStyle(fontSize: 10.5, color: palette.textMuted),
            ),
          ),
        for (int index = 0; index < _intervals.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _timeField(
                          label: 'شروع',
                          minutes: _intervals[index].start,
                          onTap: () =>
                              _pickIntervalTime(index, isStart: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _timeField(
                          label: 'پایان',
                          minutes: _intervals[index].end,
                          onTap: () =>
                              _pickIntervalTime(index, isStart: false),
                        ),
                      ),
                      IconButton(
                        tooltip: 'حذف بازه',
                        onPressed:
                            _saving ? null : () => _removeInterval(index),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: palette.danger,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => _setIntervalNow(index, isStart: true),
                        child: const Text(
                          'اکنون شروع',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => _setIntervalNow(index, isStart: false),
                        child: const Text(
                          'اکنون پایان',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  if (drafts[index].isOvernight)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'شیفت شب',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.info,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: _saving ? null : _addInterval,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('افزودن بازه'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _break,
          keyboardType: TextInputType.number,
          inputFormatters: const <TextInputFormatter>[ThousandsInputFormatter()],
          decoration: InputDecoration(
            labelText: 'استراحت (دقیقه)',
            hintText: formatNumber(settings.defaultBreakMinutes),
          ),
        ),
        if (_intervals.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            'کارکرد: ${formatMinutes(previewMinutes)}'
            '${overnight ? ' • شیفت شب' : ''}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.primary,
            ),
          ),
        ],
        if (error != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            error,
            style: TextStyle(fontSize: 11, color: palette.danger),
          ),
        ],
        if (_intervals.isNotEmpty && previewMinutes > 16 * 60) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            'کارکرد بیش از ۱۶ ساعت است؛ احتمال اشتباه وجود دارد.',
            style: TextStyle(fontSize: 11, color: palette.noticeText),
          ),
        ],
      ],
    );
  }

  Widget _shiftSelector() {
    return DropdownButtonFormField<ShiftType>(
      value: _shift,
      decoration: const InputDecoration(
        labelText: 'نوبت‌کاری',
        helperText: 'فوق‌العاده نوبت‌کاری بر اساس ساعت کارکرد روز حساب می‌شود',
      ),
      items: ShiftType.values
          .map(
            (ShiftType type) => DropdownMenuItem<ShiftType>(
              value: type,
              child: Text(shiftTypeLabel(type)),
            ),
          )
          .toList(growable: false),
      onChanged: _saving
          ? null
          : (ShiftType? value) =>
              setState(() => _shift = value ?? ShiftType.none),
    );
  }

  Widget _timeField({
    required String label,
    required int? minutes,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(
          minutes == null ? '‑' : formatClockMinutes(minutes),
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }

  Widget _minutesField({
    required TextEditingController controller,
    required String label,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      inputFormatters: const <TextInputFormatter>[ThousandsInputFormatter()],
      decoration: InputDecoration(labelText: label, hintText: '۰'),
    );
  }

  Widget _hoursField({
    required TextEditingController controller,
    required String label,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textAlign: TextAlign.center,
      inputFormatters: const <TextInputFormatter>[
        ThousandsInputFormatter(decimals: 2),
      ],
      decoration: InputDecoration(labelText: label, hintText: '۰'),
    );
  }
}
