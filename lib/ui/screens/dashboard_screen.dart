import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../models/app_settings.dart';
import '../../models/jalali_month.dart';
import '../../models/monthly_calc.dart';
import '../../models/payroll_result.dart';
import '../../models/work_day.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import '../widgets/day_entry_sheet.dart';
import '../widgets/month_selector.dart';
import '../widgets/page_body.dart';
import '../widgets/stat_card.dart';

/// Month dashboard: totals, estimated pay and fast entry.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings = ref.watch(settingsProvider);
    final JalaliMonth month = ref.watch(selectedMonthProvider);
    final PayrollResult? live = ref.watch(liveResultProvider).asData?.value;
    final MonthlyCalc? saved = ref.watch(monthCalcProvider).asData?.value;
    final List<WorkDay> days =
        ref.watch(workDaysProvider).asData?.value ?? <WorkDay>[];
    final PayrollResult? result = saved?.result ?? live;

    return PageBody(
      child: ListView(
        children: <Widget>[
          _greeting(settings, month),
          const SizedBox(height: 12),
          const MonthSelector(),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final int columns = constraints.maxWidth >= 720 ? 4 : 2;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: columns == 4 ? 1.25 : 1.35,
                children: <Widget>[
                  StatCard(
                    label: 'ساعت کارکرد',
                    value: result == null
                        ? '-'
                        : '${formatHours(result.regularHours + result.overtimeHours)} ساعت',
                    hint: result == null
                        ? null
                        : '${toPersianDigits(result.workedDays)} روز کارکرد',
                    icon: Icons.schedule,
                  ),
                  StatCard(
                    label: 'اضافه‌کاری',
                    value: result == null
                        ? '-'
                        : '${formatHours(result.overtimeHours)} ساعت',
                    hint: result == null
                        ? null
                        : 'شب‌کاری ${formatHours(result.nightHours)} ساعت',
                    icon: Icons.more_time,
                    color: AppColors.accent,
                  ),
                  StatCard(
                    label: 'ماموریت',
                    value: result == null
                        ? '-'
                        : '${toPersianDigits(result.missionDays)} روز',
                    hint: result == null
                        ? null
                        : 'مرخصی ${toPersianDigits(result.paidLeaveDays + result.unpaidLeaveDays)} روز',
                    icon: Icons.flight_takeoff,
                    color: const Color(0xFF3F6E9A),
                  ),
                  StatCard(
                    label: 'حقوق ماه',
                    value: result == null
                        ? '-'
                        : '${formatNumber(result.netPayRial / 10)} تومان',
                    hint: saved != null ? 'ذخیره‌شده' : 'تخمینی',
                    icon: Icons.payments_outlined,
                    color: AppColors.success,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showDayEntrySheet(context, DateTime.now()),
                  icon: const Icon(Icons.add_circle_outline, size: 19),
                  label: const Text('ثبت امروز'),
                ),
              ),
            ],
          ),
          if (saved != null) ...<Widget>[
            const SizedBox(height: 10),
            _savedBanner(saved),
          ],
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              const Text(
                'آخرین روزهای ثبت‌شده',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                days.isEmpty
                    ? ''
                    : '${formatDate(days.last.date)} تا ${formatDate(days.first.date)}',
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (days.isEmpty)
            _emptyState(context)
          else
            Card(
              child: Column(
                children: _recentRows(context, days),
              ),
            ),
        ],
      ),
    );
  }

  Widget _greeting(AppSettings settings, JalaliMonth month) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'سلام، ${settings.displayName}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          '${settings.jobTitle.isEmpty ? 'کارکرد' : settings.jobTitle} • ${month.label}',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _savedBanner(MonthlyCalc calc) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.lock_outline, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'این ماه ذخیره شده است (${calc.lawVersionLabel} • ${formatDateTime(calc.computedAt)}). '
              'مقادیر با تغییر قوانین عوض نمی‌شوند.',
              style: const TextStyle(fontSize: 11, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: <Widget>[
            Icon(Icons.edit_calendar_outlined,
                size: 34, color: Colors.grey.shade500),
            const SizedBox(height: 10),
            const Text(
              'برای این ماه هنوز کارکردی ثبت نشده است.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              'از تب «کارکرد» روی هر روز بزنید و یکی از دکمه‌های سریع را انتخاب کنید.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _recentRows(BuildContext context, List<WorkDay> days) {
    final List<WorkDay> sorted = List<WorkDay>.from(days)
      ..sort((WorkDay a, WorkDay b) => b.date.compareTo(a.date));
    final List<Widget> rows = <Widget>[];
    for (final WorkDay day in sorted.take(5)) {
      rows.add(
        ListTile(
          dense: true,
          onTap: () => showDayEntrySheet(context, day.date),
          title: Text(
            formatDateLong(day.date),
            style: const TextStyle(fontSize: 12.5),
          ),
          subtitle: Text(
            _daySubtitle(day),
            style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
          ),
          trailing: Text(
            '${formatHours(day.regularHours + day.overtimeHours)} ساعت',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
      );
      if (day != sorted.take(5).last) rows.add(const Divider(height: 1));
    }
    return rows;
  }

  String _daySubtitle(WorkDay day) {
    final List<String> parts = <String>[formatWeekday(day.date)];
    if (day.overtimeHours > 0) {
      parts.add('اضافه‌کاری ${formatHours(day.overtimeHours)}');
    }
    if (day.nightHours > 0) {
      parts.add('شب‌کاری ${formatHours(day.nightHours)}');
    }
    if (day.leaveType != null) parts.add('مرخصی');
    if (day.missionId != null) parts.add('ماموریت');
    if (day.isHoliday) parts.add('تعطیل');
    return parts.join(' • ');
  }
}
