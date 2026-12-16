import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/day_search.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../models/jalali_month.dart';
import '../../models/mission.dart';
import '../../models/payroll_result.dart';
import '../../models/work_day.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import '../widgets/day_entry_sheet.dart';
import '../widgets/focus_ring.dart';
import '../widgets/month_selector.dart';
import '../widgets/page_body.dart';

/// Monthly calendar with fast daily entry and a current-month search filter.
class WorkLogScreen extends ConsumerStatefulWidget {
  const WorkLogScreen({super.key});

  @override
  ConsumerState<WorkLogScreen> createState() => _WorkLogScreenState();
}

class _WorkLogScreenState extends ConsumerState<WorkLogScreen> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'work-log-search');
  bool _searchExpanded = false;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _expandSearch() {
    setState(() => _searchExpanded = true);
    // Ctrl+F keeps focus when the field is already focused.
    if (!_searchFocus.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  void _clearSearch() {
    _search.clear();
    setState(() {});
    _searchFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(searchFocusRequestProvider, (int? previous, int next) {
      _expandSearch();
    });

    final JalaliMonth month = ref.watch(selectedMonthProvider);
    final AsyncValue<List<WorkDay>> daysAsync = ref.watch(workDaysProvider);
    final List<Mission> missions =
        ref.watch(monthMissionsProvider).asData?.value ?? <Mission>[];
    final List<WorkDay> days = daysAsync.asData?.value ?? <WorkDay>[];
    final Map<String, WorkDay> byDate = <String, WorkDay>{
      for (final WorkDay day in days) dateKey(day.date): day,
    };
    final AppPalette palette = context.palette;
    final int fallbackBreak =
        ref.watch(settingsProvider).defaultBreakMinutes;
    final DateTime? selectedDay = ref.watch(workLogSelectedDayProvider);

    final String query = _search.text;
    final List<_SearchMatch> matches = <_SearchMatch>[];
    for (int i = 0; i < month.length; i++) {
      final int dayNumber = i + 1;
      final DateTime date = month.days[i];
      final WorkDay? entry = byDate[dateKey(date)];
      final Mission? mission = _missionFor(missions, date);
      final String destination = mission?.destination ?? '';
      final String leaveLabel = entry?.leaveType == null
          ? ''
          : leaveTypeLabel(entry!.leaveType!);
      if (query.trim().isEmpty ||
          matchesDaySearch(
            query,
            note: entry?.note ?? '',
            destination: destination,
            leaveLabel: leaveLabel,
            date: date,
            dayNumber: dayNumber,
          )) {
        matches.add(
          _SearchMatch(
            date: date,
            dayNumber: dayNumber,
            entry: entry,
            mission: mission,
          ),
        );
      }
    }
    final bool filtering = query.trim().isNotEmpty;
    final Set<String> matchedKeys = filtering
        ? matches.map((_SearchMatch m) => dateKey(m.date)).toSet()
        : const <String>{};

    return PageBody(
      child: ListView(
        children: <Widget>[
          const MonthSelector(),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showDayEntrySheet(context, DateTime.now()),
                  icon: const Icon(Icons.bolt, size: 18),
                  label: const Text('ثبت سریع امروز'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _jumpToToday(ref),
                icon: const Icon(Icons.today, size: 18),
                label: const Text('امروز'),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'جستجو در کارکرد',
                onPressed: () {
                  if (_searchExpanded) {
                    setState(() => _searchExpanded = false);
                    _searchFocus.unfocus();
                  } else {
                    _expandSearch();
                  }
                },
                icon: Icon(
                  _searchExpanded ? Icons.search_off : Icons.search,
                  color: palette.primary,
                ),
              ),
            ],
          ),
          if (_searchExpanded) ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _search,
              focusNode: _searchFocus,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: palette.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                filled: true,
                fillColor: palette.surfaceAlt,
                hintText: 'جستجو: یادداشت، مقصد، مرخصی یا تاریخ روز...',
                hintStyle: TextStyle(color: palette.textMuted, fontSize: 12),
                prefixIcon: Icon(Icons.search, size: 18, color: palette.textMuted),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'پاک کردن جستجو',
                        onPressed: _clearSearch,
                        icon: Icon(Icons.close, size: 18,
                            color: palette.textSecondary),
                      ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: palette.primary, width: 2),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            padding: const EdgeInsets.all(8),
            child: Column(
              children: <Widget>[
                _weekdayHeader(palette),
                const SizedBox(height: 6),
                daysAsync.isLoading && days.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _calendar(
                        month,
                        byDate,
                        missions,
                        ref,
                        context,
                        fallbackBreak,
                        selectedDay,
                        matchedKeys,
                        filtering,
                      ),
              ],
            ),
          ),
          if (filtering) ...<Widget>[
            const SizedBox(height: 12),
            _searchResults(context, matches, fallbackBreak),
          ],
          const SizedBox(height: 12),
          _legend(palette),
          const SizedBox(height: 12),
          _monthSummary(context, ref),
        ],
      ),
    );
  }

  void _jumpToToday(WidgetRef ref) {
    selectMonth(ref, JalaliMonth.current());
  }

  Widget _searchResults(
    BuildContext context,
    List<_SearchMatch> matches,
    int fallbackBreak,
  ) {
    final AppPalette palette = context.palette;
    if (matches.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: <Widget>[
              Icon(Icons.search_off, size: 30, color: palette.textFaint),
              const SizedBox(height: 8),
              Text(
                'موردی پیدا نشد',
                style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Column(
        children: <Widget>[
          for (int i = 0; i < matches.length; i++) ...<Widget>[
            AppFocusRing(
              borderRadius: 10,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              child: ListTile(
                dense: true,
                onTap: () => showDayEntrySheet(context, matches[i].date),
                title: Text(
                  formatDateLong(matches[i].date),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.textPrimary,
                  ),
                ),
                subtitle: Text(
                  _matchSubtitle(matches[i]),
                  style: TextStyle(fontSize: 10.5, color: palette.textSecondary),
                ),
                trailing: Text(
                  matches[i].dayNumber.toString(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.primary,
                  ),
                ),
              ),
            ),
            if (i != matches.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  String _matchSubtitle(_SearchMatch match) {
    final List<String> parts = <String>[];
    if (match.mission != null) parts.add('ماموریت: ${match.mission!.destination}');
    if (match.entry?.leaveType != null) {
      parts.add(leaveTypeLabel(match.entry!.leaveType!));
    }
    if ((match.entry?.note ?? '').trim().isNotEmpty) {
      parts.add(match.entry!.note.trim());
    }
    if (parts.isEmpty) return formatDate(match.date);
    return parts.join(' • ');
  }

  Widget _weekdayHeader(AppPalette palette) {
    return Row(
      children: List<Widget>.generate(7, (int index) {
        final bool friday = index == 6;
        return Expanded(
          child: Center(
            child: Text(
              jalaliWeekdayNames[index],
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: friday ? palette.danger : palette.textSecondary,
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _calendar(
    JalaliMonth month,
    Map<String, WorkDay> byDate,
    List<Mission> missions,
    WidgetRef ref,
    BuildContext context,
    int fallbackBreak,
    DateTime? selectedDay,
    Set<String> matchedKeys,
    bool filtering,
  ) {
    final int leading = persianWeekdayIndex(month.firstDay);
    final int total = leading + month.length;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        mainAxisExtent: 56,
      ),
      itemCount: total,
      itemBuilder: (BuildContext context, int index) {
        if (index < leading) return const SizedBox.shrink();
        final int dayNumber = index - leading + 1;
        final DateTime date = month.days[dayNumber - 1];
        final WorkDay? entry = byDate[dateKey(date)];
        final bool friday = persianWeekdayIndex(date) == 6;
        final Mission? mission = _missionFor(missions, date);
        final bool visible = !filtering || matchedKeys.contains(dateKey(date));
        final bool selected = selectedDay != null &&
            dateKey(selectedDay) == dateKey(date);
        return _DayCell(
          date: date,
          dayNumber: dayNumber,
          entry: visible ? entry : null,
          friday: friday,
          mission: visible ? mission : null,
          fallbackBreak: fallbackBreak,
          selected: selected,
          onTap: () => showDayEntrySheet(context, date),
        );
      },
    );
  }

  Mission? _missionFor(List<Mission> missions, DateTime date) {
    for (final Mission mission in missions) {
      if (mission.covers(date)) return mission;
    }
    return null;
  }

  Widget _legend(AppPalette palette) {
    Widget item(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: <Widget>[
        item(palette.success, 'کارکرد'),
        item(palette.info, 'ماموریت'),
        item(palette.warning, 'مرخصی'),
        item(palette.holidaySwatch, 'تعطیل'),
      ],
    );
  }

  Widget _monthSummary(BuildContext context, WidgetRef ref) {
    final AppPalette palette = context.palette;
    final PayrollResult? totals =
        ref.watch(monthTotalsProvider).asData?.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _summaryItem(
                palette,
                'جمع ساعت',
                totals == null
                    ? '-'
                    : '${formatHours(totals.regularHours + totals.overtimeHours)} ساعت',
              ),
            ),
            Expanded(
              child: _summaryItem(
                palette,
                'اضافه‌کاری',
                totals == null ? '-' : formatMinutes(totals.overtimeMinutes),
              ),
            ),
            Expanded(
              child: _summaryItem(
                palette,
                'ماموریت',
                totals == null ? '-' : '${toPersianDigits(totals.missionDays)} روز',
              ),
            ),
            Expanded(
              child: _summaryItem(
                palette,
                'مرخصی',
                totals == null
                    ? '-'
                    : '${toPersianDigits(totals.paidLeaveDays + totals.unpaidLeaveDays)} روز',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryItem(AppPalette palette, String label, String value) {
    return Column(
      children: <Widget>[
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: palette.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: palette.textMuted),
        ),
      ],
    );
  }
}

class _SearchMatch {
  const _SearchMatch({
    required this.date,
    required this.dayNumber,
    required this.entry,
    required this.mission,
  });

  final DateTime date;
  final int dayNumber;
  final WorkDay? entry;
  final Mission? mission;
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.dayNumber,
    required this.entry,
    required this.friday,
    required this.mission,
    required this.fallbackBreak,
    required this.selected,
    required this.onTap,
  });

  final DateTime date;
  final int dayNumber;
  final WorkDay? entry;
  final bool friday;
  final Mission? mission;
  final int fallbackBreak;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final bool hasHours = entry != null &&
        entry!.displayWorkedMinutes(fallbackBreakMinutes: fallbackBreak) > 0;
    final bool holiday = entry?.isHoliday ?? false;

    Color background = palette.surface;
    Color border = palette.divider;
    if (friday || holiday) {
      background = palette.holidayBg;
      border = palette.holidayBorder;
    }
    if (hasHours) {
      background = palette.workedBg;
      border = palette.workedBorder;
    }

    final List<Widget> dots = <Widget>[];
    if (mission != null) {
      dots.add(_dot(palette.info));
    }
    if (entry?.leaveType != null) {
      dots.add(_dot(palette.warning));
    }

    String? sub;
    if (hasHours) {
      sub = formatMinutesCompact(
        entry!.displayWorkedMinutes(fallbackBreakMinutes: fallbackBreak),
      );
    } else if (mission != null) {
      sub = 'ماموریت';
    } else if (entry?.leaveType != null) {
      sub = 'مرخصی';
    } else if (holiday) {
      sub = 'تعطیل';
    }

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? palette.primary : border,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                toPersianDigits(dayNumber),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: (friday || holiday)
                      ? palette.danger
                      : palette.textPrimary,
                ),
              ),
              const SizedBox(height: 1),
              if (sub != null)
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontSize: 8.5,
                    color: palette.textSecondary,
                  ),
                ),
              if (dots.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: dots,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color color) => Container(
        width: 5,
        height: 5,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}
