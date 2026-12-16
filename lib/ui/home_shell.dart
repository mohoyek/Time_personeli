import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/form_save_registry.dart';
import '../core/shortcuts.dart';
import '../models/jalali_month.dart';
import '../providers/app_providers.dart';
import '../ui/widgets/day_entry_sheet.dart';
import '../ui/widgets/focus_ring.dart';
import '../ui/widgets/quick_settings_sheet.dart';
import 'screens/dashboard_screen.dart';
import 'screens/missions_screen.dart';
import 'screens/more_screen.dart';
import 'screens/payroll_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/work_log_screen.dart';

/// Root navigation. Five tabs; the fifth opens the secondary screens.
///
/// Also owns the global Windows keyboard shortcuts.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;
  final FocusNode _focusNode = FocusNode(debugLabel: 'app-shortcuts');

  static const List<Widget> _screens = <Widget>[
    DashboardScreen(),
    WorkLogScreen(),
    MissionsScreen(),
    PayrollScreen(),
    MoreScreen(),
  ];

  static const List<String> _titles = <String>[
    'داشبورد',
    'کارکرد ماه',
    'ماموریت‌ها',
    'حقوق ماه',
    'بیشتر',
  ];

  static const List<NavigationDestination> _destinations =
      <NavigationDestination>[
    NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: 'داشبورد',
    ),
    NavigationDestination(
      icon: Icon(Icons.calendar_month_outlined),
      selectedIcon: Icon(Icons.calendar_month),
      label: 'کارکرد',
    ),
    NavigationDestination(
      icon: Icon(Icons.flight_takeoff_outlined),
      selectedIcon: Icon(Icons.flight_takeoff),
      label: 'ماموریت',
    ),
    NavigationDestination(
      icon: Icon(Icons.payments_outlined),
      selectedIcon: Icon(Icons.payments),
      label: 'حقوق',
    ),
    NavigationDestination(
      icon: Icon(Icons.more_horiz),
      selectedIcon: Icon(Icons.more_horiz),
      label: 'بیشتر',
    ),
  ];

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  bool _isTextInputFocused() {
    final FocusNode? focus = FocusManager.instance.primaryFocus;
    final BuildContext? context = focus?.context;
    if (context == null) return false;
    if (context.widget is EditableText) return true;
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final ShortcutAction? action = mapShortcut(
      event.logicalKey,
      control: keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
      textInputFocused: _isTextInputFocused(),
    );
    if (action == null) return KeyEventResult.ignored;
    return _runShortcut(action) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  bool _runShortcut(ShortcutAction action) {
    switch (action) {
      case ShortcutAction.previousDay:
        if (_index != 1) return false;
        _moveDay(-1);
        return true;
      case ShortcutAction.nextDay:
        if (_index != 1) return false;
        _moveDay(1);
        return true;
      case ShortcutAction.previousMonth:
        if (_index != 1) return false;
        _moveMonth(-1);
        return true;
      case ShortcutAction.nextMonth:
        if (_index != 1) return false;
        _moveMonth(1);
        return true;
      case ShortcutAction.save:
        FormSaveRegistry.saveCurrent();
        return true;
      case ShortcutAction.newDay:
        showDayEntrySheet(context, DateTime.now());
        return true;
      case ShortcutAction.focusSearch:
        if (_index != 1) setState(() => _index = 1);
        ref.read(searchFocusRequestProvider.notifier).state++;
        return true;
      case ShortcutAction.openReports:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => const ReportsScreen(),
          ),
        );
        return true;
      case ShortcutAction.openSettings:
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (BuildContext context) => const SettingsScreen(),
          ),
        );
        return true;
      case ShortcutAction.escape:
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).maybePop();
          return true;
        }
        return false;
      case ShortcutAction.nextField:
        FocusManager.instance.primaryFocus?.nextFocus();
        return true;
    }
  }

  void _moveMonth(int delta) {
    final JalaliMonth month = ref.read(selectedMonthProvider);
    selectMonth(ref, delta < 0 ? month.previous : month.next);
  }

  void _moveDay(int delta) {
    final JalaliMonth month = ref.read(selectedMonthProvider);
    final DateTime selected =
        ref.read(workLogSelectedDayProvider) ?? month.firstDay;
    final DateTime target = DateTime(
      selected.year,
      selected.month,
      selected.day + delta,
    );
    ref.read(workLogSelectedDayProvider.notifier).state = target;
    if (!month.contains(target)) {
      selectMonth(ref, JalaliMonth.fromDate(target));
    }
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const SettingsScreen(),
      ),
    );
  }

  List<Widget> _appBarActions() {
    if (_index != 0) return const <Widget>[];
    return <Widget>[
      AppFocusRing(
        borderRadius: 22,
        child: IconButton(
          tooltip: 'تنظیمات سریع',
          onPressed: () => showQuickSettingsSheet(context),
          icon: const Icon(Icons.tune),
        ),
      ),
      AppFocusRing(
        borderRadius: 22,
        child: IconButton(
          tooltip: 'تنظیمات',
          onPressed: _openSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.sizeOf(context).width >= 820;
    final Widget body = IndexedStack(index: _index, children: _screens);

    Widget shell(Scaffold scaffold) => Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _onKeyEvent,
          child: scaffold,
        );

    if (wide) {
      return shell(
        Scaffold(
          appBar: AppBar(
            title: Text(
              _titles[_index],
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            actions: _appBarActions(),
          ),
          body: Row(
            children: <Widget>[
              NavigationRail(
                selectedIndex: _index,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (int value) =>
                    setState(() => _index = value),
                destinations: _destinations
                    .map(
                      (NavigationDestination item) =>
                          NavigationRailDestination(
                        icon: item.icon,
                        selectedIcon: item.selectedIcon,
                        label: Text(item.label),
                      ),
                    )
                    .toList(growable: false),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    return shell(
      Scaffold(
        appBar: AppBar(
          title: Text(
            _titles[_index],
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          actions: _appBarActions(),
        ),
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (int value) => setState(() => _index = value),
          destinations: _destinations,
        ),
      ),
    );
  }
}
