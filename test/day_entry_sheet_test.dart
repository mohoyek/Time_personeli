import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/labels.dart';
import 'package:time_personeli/models/work_day.dart';
import 'package:time_personeli/ui/widgets/day_entry_sheet.dart';

/// Section 4: day sheet visibility for floating/manual mode and shift selector.
void main() {
  group('day sheet layout', () {
    test('floating mode hides manual hours and overtime', () {
      final DaySheetLayout layout = DaySheetLayout.resolve(
        attendanceMode: true,
        hasIntervalRows: false,
        hasManualRow: false,
        shiftWorkEnabled: true,
      );

      // Intervals, break and add-interval stay visible.
      expect(layout.showIntervals, isTrue);
      // «ساعت عادی» and «اضافه‌کاری (دقیقه)» are hidden.
      expect(layout.showManualHours, isFalse);
      // The shift selector is visible.
      expect(layout.showShiftSelector, isTrue);
    });

    test('manual mode shows hours, overtime and the shift selector', () {
      final DaySheetLayout layout = DaySheetLayout.resolve(
        attendanceMode: false,
        hasIntervalRows: false,
        hasManualRow: false,
        shiftWorkEnabled: true,
      );

      expect(layout.showIntervals, isFalse);
      expect(layout.showManualHours, isTrue);
      expect(layout.showShiftSelector, isTrue);
    });

    test('a loaded manual row in a floating month stays manual', () {
      final DaySheetLayout layout = DaySheetLayout.resolve(
        attendanceMode: true,
        hasIntervalRows: false,
        hasManualRow: true,
        shiftWorkEnabled: true,
      );

      expect(layout.showIntervals, isFalse);
      expect(layout.showManualHours, isTrue);
      expect(layout.showShiftSelector, isTrue);
    });

    test('a day with interval rows stays floating in a manual month', () {
      final DaySheetLayout layout = DaySheetLayout.resolve(
        attendanceMode: false,
        hasIntervalRows: true,
        hasManualRow: false,
        shiftWorkEnabled: true,
      );

      expect(layout.showIntervals, isTrue);
      expect(layout.showManualHours, isFalse);
      expect(layout.showShiftSelector, isTrue);
    });

    test('shift selector is hidden when shift work is disabled', () {
      final DaySheetLayout manual = DaySheetLayout.resolve(
        attendanceMode: false,
        hasIntervalRows: false,
        hasManualRow: false,
        shiftWorkEnabled: false,
      );
      final DaySheetLayout floating = DaySheetLayout.resolve(
        attendanceMode: true,
        hasIntervalRows: false,
        hasManualRow: false,
        shiftWorkEnabled: false,
      );

      expect(manual.showShiftSelector, isFalse);
      expect(floating.showShiftSelector, isFalse);
      expect(manual.showManualHours, isTrue);
      expect(floating.showIntervals, isTrue);
    });
  });

  group('shift work options', () {
    test('shift types map to Persian labels', () {
      expect(shiftTypeLabel(ShiftType.none), 'بدون نوبت');
      expect(shiftTypeLabel(ShiftType.morning), 'صبح‌کاری');
      expect(shiftTypeLabel(ShiftType.evening), 'عصرکاری');
      expect(shiftTypeLabel(ShiftType.night), 'شب‌کاری');
    });
  });
}
