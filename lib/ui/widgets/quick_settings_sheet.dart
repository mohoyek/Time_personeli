import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../providers/app_providers.dart';
import '../../services/attendance_service.dart';
import '../theme.dart';
import 'focus_ring.dart';

/// Opens the small «Quick settings» bottom sheet from the dashboard.
Future<void> showQuickSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext context) => const QuickSettingsSheet(),
  );
}

/// Three frequently used settings. Every change is saved at once and never
/// recalculates or rewrites a saved month snapshot.
class QuickSettingsSheet extends ConsumerStatefulWidget {
  const QuickSettingsSheet({super.key});

  @override
  ConsumerState<QuickSettingsSheet> createState() => _QuickSettingsSheetState();
}

class _QuickSettingsSheetState extends ConsumerState<QuickSettingsSheet> {
  Future<void> _apply(AppSettings Function(AppSettings current) change) async {
    final AppSettings current =
        await ref.read(repositoryProvider).loadSettings();
    await ref.read(settingsProvider.notifier).save(change(current));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('ذخیره شد'),
          duration: Duration(seconds: 1),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final AppSettings settings = ref.watch(settingsProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.tune, size: 18, color: palette.primary),
                const SizedBox(width: 8),
                Text(
                  'تنظیمات سریع',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppFocusRing(
              borderRadius: 10,
              child: SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(
                  'متأهل',
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.textPrimary,
                  ),
                ),
                value: settings.isMarried,
                onChanged: (bool value) =>
                    _apply((AppSettings s) => s.copyWith(isMarried: value)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'حالت ثبت',
              style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
            ),
            const SizedBox(height: 6),
            AppFocusRing(
              borderRadius: 10,
              child: SegmentedButton<WorkEntryMode>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<WorkEntryMode>>[
                  ButtonSegment<WorkEntryMode>(
                    value: WorkEntryMode.manual,
                    label: Text('دستی'),
                  ),
                  ButtonSegment<WorkEntryMode>(
                    value: WorkEntryMode.attendance,
                    label: Text('شناور'),
                  ),
                ],
                selected: <WorkEntryMode>{settings.workEntryMode},
                onSelectionChanged: (Set<WorkEntryMode> value) => _apply(
                  (AppSettings s) => s.copyWith(workEntryMode: value.first),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'حالت اضافه‌کاری',
              style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
            ),
            const SizedBox(height: 6),
            AppFocusRing(
              borderRadius: 10,
              child: SegmentedButton<OvertimeMode>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<OvertimeMode>>[
                  ButtonSegment<OvertimeMode>(
                    value: OvertimeMode.law,
                    label: Text('قانون کار'),
                  ),
                  ButtonSegment<OvertimeMode>(
                    value: OvertimeMode.fixedHourly,
                    label: Text('ثابت ساعتی'),
                  ),
                ],
                selected: <OvertimeMode>{settings.overtimeMode},
                onSelectionChanged: (Set<OvertimeMode> value) => _apply(
                  (AppSettings s) => s.copyWith(overtimeMode: value.first),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'محاسبات ذخیره‌شده تغییر نمی‌کنند',
              style: TextStyle(
                fontSize: 10.5,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
