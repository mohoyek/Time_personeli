import 'package:flutter/services.dart';

/// Global keyboard commands of the app (Windows desktop shortcuts).
enum ShortcutAction {
  previousDay,
  nextDay,
  previousMonth,
  nextMonth,
  save,
  newDay,
  focusSearch,
  openReports,
  openSettings,
  escape,
  nextField,
}

/// Maps one key press to an app action.
///
/// This is a pure function so it can be unit-tested without a window or real
/// focus. [textInputFocused] hides shortcuts that would steal typing, except
/// Ctrl+S (save), Esc (close) and Enter (next field).
ShortcutAction? mapShortcut(
  LogicalKeyboardKey key, {
  required bool control,
  required bool textInputFocused,
  bool shift = false,
  bool alt = false,
}) {
  if (shift || alt) return null;

  if (control) {
    if (key == LogicalKeyboardKey.keyS) return ShortcutAction.save;
    if (textInputFocused) return null;
    if (key == LogicalKeyboardKey.keyN) return ShortcutAction.newDay;
    if (key == LogicalKeyboardKey.keyF) return ShortcutAction.focusSearch;
    if (key == LogicalKeyboardKey.keyE) return ShortcutAction.openReports;
    if (key == LogicalKeyboardKey.comma) return ShortcutAction.openSettings;
    return null;
  }

  if (key == LogicalKeyboardKey.escape) return ShortcutAction.escape;

  if (textInputFocused) {
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return ShortcutAction.nextField;
    }
    return null;
  }

  switch (key) {
    case LogicalKeyboardKey.arrowLeft:
      return ShortcutAction.previousDay;
    case LogicalKeyboardKey.arrowRight:
      return ShortcutAction.nextDay;
    case LogicalKeyboardKey.arrowUp:
      return ShortcutAction.previousMonth;
    case LogicalKeyboardKey.arrowDown:
      return ShortcutAction.nextMonth;
    default:
      return null;
  }
}

/// Rows of the «Keyboard shortcuts» dialog. Kept here so labels and mapping
/// stay in one place.
const List<List<String>> keyboardShortcutRows = <List<String>>[
  <String>['Ctrl + N', 'ثبت سریع امروز'],
  <String>['Ctrl + S', 'ذخیره فرم باز'],
  <String>['Ctrl + F', 'جستجو در کارکرد'],
  <String>['Ctrl + E', 'گزارش‌ها و خروجی'],
  <String>['Ctrl + ,', 'تنظیمات'],
  <String>['Esc', 'بستن بدون ذخیره'],
  <String>['Enter', 'فیلد بعدی در فرم روز'],
  <String>['← / →', 'روز قبل / روز بعد در کارکرد'],
  <String>['↑ / ↓', 'ماه قبل / ماه بعد در کارکرد'],
];
