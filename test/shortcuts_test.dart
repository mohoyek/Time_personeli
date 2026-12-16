import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/shortcuts.dart';

/// Pure mapping of keys to app shortcuts. No window or real focus is used.
void main() {
  ShortcutAction? map(
    LogicalKeyboardKey key, {
    bool control = false,
    bool textInputFocused = false,
  }) =>
      mapShortcut(
        key,
        control: control,
        textInputFocused: textInputFocused,
      );

  test('arrow keys navigate days and months when no text field is focused', () {
    expect(map(LogicalKeyboardKey.arrowLeft), ShortcutAction.previousDay);
    expect(map(LogicalKeyboardKey.arrowRight), ShortcutAction.nextDay);
    expect(map(LogicalKeyboardKey.arrowUp), ShortcutAction.previousMonth);
    expect(map(LogicalKeyboardKey.arrowDown), ShortcutAction.nextMonth);
  });

  test('Ctrl shortcuts map to app actions', () {
    expect(
      map(LogicalKeyboardKey.keyS, control: true),
      ShortcutAction.save,
    );
    expect(
      map(LogicalKeyboardKey.keyN, control: true),
      ShortcutAction.newDay,
    );
    expect(
      map(LogicalKeyboardKey.keyF, control: true),
      ShortcutAction.focusSearch,
    );
    expect(
      map(LogicalKeyboardKey.keyE, control: true),
      ShortcutAction.openReports,
    );
    expect(
      map(LogicalKeyboardKey.comma, control: true),
      ShortcutAction.openSettings,
    );
  });

  test('text input blocks navigation shortcuts but keeps save, escape and enter',
      () {
    expect(
      map(LogicalKeyboardKey.arrowLeft, textInputFocused: true),
      isNull,
    );
    expect(
      map(LogicalKeyboardKey.keyN, control: true, textInputFocused: true),
      isNull,
    );
    expect(
      map(LogicalKeyboardKey.keyF, control: true, textInputFocused: true),
      isNull,
    );
    expect(
      map(LogicalKeyboardKey.keyS, control: true, textInputFocused: true),
      ShortcutAction.save,
    );
    expect(
      map(LogicalKeyboardKey.escape, textInputFocused: true),
      ShortcutAction.escape,
    );
    expect(
      map(LogicalKeyboardKey.enter, textInputFocused: true),
      ShortcutAction.nextField,
    );
    expect(
      map(LogicalKeyboardKey.numpadEnter, textInputFocused: true),
      ShortcutAction.nextField,
    );
  });

  test('Shift or Alt combinations are not app shortcuts', () {
    expect(
      mapShortcut(
        LogicalKeyboardKey.keyS,
        control: true,
        shift: true,
        textInputFocused: false,
      ),
      isNull,
    );
    expect(
      mapShortcut(
        LogicalKeyboardKey.arrowLeft,
        control: false,
        alt: true,
        textInputFocused: false,
      ),
      isNull,
    );
  });

  test('Escape and Enter map without modifiers', () {
    expect(map(LogicalKeyboardKey.escape), ShortcutAction.escape);
    expect(map(LogicalKeyboardKey.enter, textInputFocused: true),
        ShortcutAction.nextField);
  });

  test('shortcut dialog rows cover every action label', () {
    expect(keyboardShortcutRows, hasLength(9));
    expect(
      keyboardShortcutRows.map((List<String> row) => row[0]),
      contains('Ctrl + S'),
    );
  });
}
