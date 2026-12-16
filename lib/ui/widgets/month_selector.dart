import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/jalali_month.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import 'focus_ring.dart';

/// Month pager shared by the dashboard, work log, payroll and reports.
class MonthSelector extends ConsumerWidget {
  const MonthSelector({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppPalette palette = context.palette;
    final JalaliMonth month = ref.watch(selectedMonthProvider);
    final JalaliMonth current = JalaliMonth.current();
    final bool isCurrent = month == current;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 4 : 8,
        vertical: compact ? 2 : 6,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          AppFocusRing(
            borderRadius: 22,
            child: IconButton(
              tooltip: 'ماه قبل',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                selectMonth(ref, month.previous);
              },
              icon: const Icon(Icons.chevron_right),
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                selectMonth(ref, JalaliMonth.current());
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: <Widget>[
                    Text(
                      month.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: compact ? 14 : 16,
                        color: palette.primary,
                      ),
                    ),
                    if (!isCurrent)
                      Text(
                        'برای بازگشت به ماه جاری بزنید',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: palette.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          AppFocusRing(
            borderRadius: 22,
            child: IconButton(
              tooltip: 'ماه بعد',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                selectMonth(ref, month.next);
              },
              icon: const Icon(Icons.chevron_left),
            ),
          ),
          AppFocusRing(
            borderRadius: 10,
            child: Tooltip(
              message: 'رفتن به ماه جاری',
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  selectMonth(ref, JalaliMonth.current());
                },
                child: const Text('امروز', style: TextStyle(fontSize: 11.5)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
