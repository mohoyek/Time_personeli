import 'package:flutter/material.dart';

import 'screens/dashboard_screen.dart';
import 'screens/missions_screen.dart';
import 'screens/more_screen.dart';
import 'screens/payroll_screen.dart';
import 'screens/work_log_screen.dart';

/// Root navigation. Five tabs; the fifth opens the secondary screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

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
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.sizeOf(context).width >= 820;
    final Widget body = IndexedStack(index: _index, children: _screens);

    if (wide) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            _titles[_index],
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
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
                    (NavigationDestination item) => NavigationRailDestination(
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
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titles[_index],
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int value) => setState(() => _index = value),
        destinations: _destinations,
      ),
    );
  }
}
