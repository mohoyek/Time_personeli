import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../providers/app_providers.dart';
import '../theme.dart';
import '../widgets/page_body.dart';
import 'backup_screen.dart';
import 'reports_screen.dart';
import 'rules_screen.dart';
import 'settings_screen.dart';

/// Secondary destinations.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageBody(
      maxWidth: 700,
      child: ListView(
        children: <Widget>[
          _tile(
            context,
            icon: Icons.gavel_outlined,
            title: 'قوانین محاسبه',
            subtitle: 'پارامترها، تاریخ اعمال و تاریخچه تغییرات',
            builder: (BuildContext context) => const RulesScreen(),
          ),
          const SizedBox(height: 10),
          _tile(
            context,
            icon: Icons.summarize_outlined,
            title: 'گزارش‌ها و خروجی',
            subtitle: 'خروجی اکسل، پیش‌نمایش و چاپ PDF',
            builder: (BuildContext context) => const ReportsScreen(),
          ),
          const SizedBox(height: 10),
          _tile(
            context,
            icon: Icons.backup_outlined,
            title: 'پشتیبان‌گیری و بازیابی',
            subtitle: 'پشتیبان zip، بازیابی و بازگردانی',
            builder: (BuildContext context) => const BackupScreen(),
          ),
          const SizedBox(height: 10),
          _tile(
            context,
            icon: Icons.settings_outlined,
            title: 'تنظیمات',
            subtitle: 'اطلاعات شخصی و تنظیمات چاپ',
            builder: (BuildContext context) => const SettingsScreen(),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.wifi_off, size: 18,
                      color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${AppInfo.appName} نسخه ${AppInfo.version} • بدون اینترنت، '
                      'بدون حساب کاربری، همه داده‌ها روی همین دستگاه.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.7,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required WidgetBuilder builder,
  }) {
    return Card(
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 20, color: AppColors.primary),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
        ),
        trailing: const Icon(Icons.chevron_left, size: 18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: builder),
        ),
      ),
    );
  }
}
