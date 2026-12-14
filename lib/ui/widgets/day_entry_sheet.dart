import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../models/app_settings.dart';
import '../../models/jalali_month.dart';
import '../../models/mission.dart';
import '../../models/work_day.dart';
import '../../providers/app_providers.dart';
import '../../services/attendance_service.dart';
import '../theme.dart';
import 'number_input_formatter.dart';

/// Opens the fast daily entry sheet.
///
/// Two taps are enough for a normal day: tap the day, tap a preset.
Future<void> showDayEntrySheet(BuildContext context, DateTime date) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext context) => DayEntrySheet(date: date),
  );
}

class DayEntrySheet extends ConsumerStatefulWidget {
  const DayEntrySheet({super.key, required this.date});

  final DateTime date;

  @override
  ConsumerState<DayEntrySheet> createState() => _DayEntrySheetState();
}

class _DayEntrySheetState extends ConsumerState<DayEntrySheet> {
  final TextEditingController _regular = TextEditingController();
  final TextEditingController _overtime = TextEditingController();
  final TextEditingController _night = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _break = TextEditingController();

  int? _clockIn;
  int? _clockOut;

  bool _holiday = false;
  LeaveType? _leave;
  int? _missionId;
  bool _loading = true;
  bool _saving = false;
  bool _hadEntry = false;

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
    if (!mounted) return;
    setState(() {
      _loading = false;
      _hadEntry = day != null;
      if (day != null) {
        _regular.text = _hoursText(day.regularHours);
        _overtime.text = _minutesText(day.overtimeMinutes);
        _night.text = _hoursText(day.nightHours);
        _note.text = day.note;
        _holiday = day.isHoliday;
        _leave = day.leaveType;
        _missionId = day.missionId;
        _clockIn = day.clockInMinutes;
        _clockOut = day.clockOutMinutes;
        _break.text =
            day.breakMinutes == null ? '' : formatNumber(day.breakMinutes!);
      }
    });
  }

  String _hoursText(double value) =>
      value == 0 ? '' : formatNumber(value, decimals: 2);

  String _minutesText(int value) => value == 0 ? '' : formatNumber(value);

  Future<void> _persist(WorkDay day) async {
    setState(() => _saving = true);
    await ref.read(repositoryProvider).upsertWorkDay(day);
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

  /// Opens a time picker and stores the result as minutes from midnight.
  Future<void> _pickTime({required bool isStart}) async {
    final DateTime now = DateTime.now();
    final int current = (isStart ? _clockIn : _clockOut) ??
        (now.hour * 60 + now.minute);
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: isStart ? 'ساعت ورود' : 'ساعت خروج',
    );
    if (picked == null) return;
    setState(() {
      final int value = picked.hour * 60 + picked.minute;
      if (isStart) {
        _clockIn = value;
      } else {
        _clockOut = value;
      }
    });
  }

  void _setNow({required bool isStart}) {
    final DateTime now = DateTime.now();
    final int value = now.hour * 60 + now.minute;
    setState(() {
      if (isStart) {
        _clockIn = value;
      } else {
        _clockOut = value;
      }
    });
  }

  Future<void> _saveForm() async {
    final AppSettings settings = ref.read(settingsProvider);
    final bool hasClock = _clockIn != null && _clockOut != null;
    final bool attendanceRow = settings.usesAttendance && hasClock;
    final WorkDay day = WorkDay(
      date: widget.date,
      regularHours:
          attendanceRow ? 0 : parseDecimal(_regular.text),
      overtimeMinutes: attendanceRow ? 0 : parseInteger(_overtime.text),
      nightHours: parseDecimal(_night.text),
      isHoliday: _holiday,
      leaveType: _leave,
      missionId: _missionId,
      note: _note.text.trim(),
      clockInMinutes: attendanceRow ? _clockIn : null,
      clockOutMinutes: attendanceRow ? _clockOut : null,
      breakMinutes: attendanceRow && _break.text.trim().isNotEmpty
          ? parseInteger(_break.text)
          : null,
      updatedAt: DateTime.now(),
    );
    if (day.isEmptyEntry) {
      await _delete(confirm: false);
      return;
    }
    await _persist(day);
  }

  Future<void> _applyPreset({
    double regular = 0,
    int overtimeMinutes = 0,
    double night = 0,
    bool holiday = false,
    LeaveType? leave,
  }) async {
    await _persist(
      WorkDay(
        date: widget.date,
        regularHours: regular,
        overtimeMinutes: overtimeMinutes,
        nightHours: night,
        isHoliday: holiday,
        leaveType: leave,
        missionId: _missionId,
        note: _note.text.trim(),
        updatedAt: DateTime.now(),
      ),
    );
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
    final JalaliMonth month = ref.watch(selectedMonthProvider);
    final List<Mission> missions =
        ref.watch(monthMissionsProvider).asData?.value ?? <Mission>[];
    final AppSettings settings = ref.watch(settingsProvider);
    final bool attendanceMode = settings.usesAttendance;
    final bool hasClock = _clockIn != null && _clockOut != null;
    final int effectiveBreak = _break.text.trim().isEmpty
        ? settings.defaultBreakMinutes
        : parseInteger(_break.text);
    final AttendanceDay? attendance = hasClock
        ? AttendanceDay(
            clockInMinutes: _clockIn!,
            clockOutMinutes: _clockOut!,
            breakMinutes: effectiveBreak,
          )
        : null;
    final bool showHours = !attendanceMode || !hasClock;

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
                              '${formatWeekday(widget.date)} • ${month.label}',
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
                  if (attendanceMode) ...<Widget>[
                    _attendanceBlock(palette, settings, attendance),
                    const SizedBox(height: 14),
                  ],
                  if (!attendanceMode)
                    Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      _preset(context, '۸ ساعت',
                          () => _applyPreset(regular: 8)),
                      _preset(context, '۸ + ۲',
                          () => _applyPreset(regular: 8, overtimeMinutes: 120)),
                      _preset(context, '۱۰ ساعت',
                          () => _applyPreset(regular: 8, overtimeMinutes: 120)),
                      _preset(context, 'شب‌کاری',
                          () => _applyPreset(regular: 8, night: 4)),
                      _preset(context, 'تعطیل',
                          () => _applyPreset(regular: 8, holiday: true)),
                      _preset(context, 'مرخصی',
                          () => _applyPreset(leave: LeaveType.paid)),
                    ],
                  ),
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
                        const SizedBox(width: 8),
                        Expanded(
                          child: _hoursField(
                            controller: _night,
                            label: 'شب‌کاری',
                          ),
                        ),
                      ],
                    ),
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

  Widget _preset(BuildContext context, String label, VoidCallback onTap) {
    final AppPalette palette = context.palette;
    return ActionChip(
      label: Text(label),
      onPressed: _saving ? null : onTap,
      backgroundColor: palette.primarySoft,
      labelStyle: TextStyle(
        color: palette.primary,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  /// Clock-in / clock-out block, shown in attendance mode.
  Widget _attendanceBlock(
    AppPalette palette,
    AppSettings settings,
    AttendanceDay? attendance,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _timeField(
                label: 'ورود',
                minutes: _clockIn,
                onTap: () => _pickTime(isStart: true),
                onNow: () => _setNow(isStart: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _timeField(
                label: 'خروج',
                minutes: _clockOut,
                onTap: () => _pickTime(isStart: false),
                onNow: () => _setNow(isStart: false),
              ),
            ),
          ],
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
        if (attendance != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            'کارکرد: ${formatMinutes(attendance.workedMinutes)}'
            '${attendance.isOvernight ? ' • شیفت شب' : ''}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.primary,
            ),
          ),
          if (attendance.looksWrong) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              attendance.hasSameTime
                  ? 'ساعت ورود و خروج یکسان است؛ کارکرد صفر می‌شود.'
                  : 'کارکرد بیش از ۱۶ ساعت است؛ احتمال اشتباه وجود دارد.',
              style: TextStyle(fontSize: 11, color: palette.noticeText),
            ),
          ],
        ],
      ],
    );
  }

  Widget _timeField({
    required String label,
    required int? minutes,
    required VoidCallback onTap,
    required VoidCallback onNow,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: TextButton(
            onPressed: onNow,
            child: const Text('اکنون', style: TextStyle(fontSize: 11)),
          ),
        ),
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
