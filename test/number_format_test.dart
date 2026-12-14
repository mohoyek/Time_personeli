import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/core/format.dart';
import 'package:time_personeli/ui/widgets/number_input_formatter.dart';

/// One Persian formatter for the whole app: Persian digits, «٬» as the
/// thousand separator, «٫» as the decimal separator.
void main() {
  group('formatNumber', () {
    test('groups thousands with the Persian separator', () {
      expect(formatNumber(1000), '۱٬۰۰۰');
      expect(formatNumber(1234567), '۱٬۲۳۴٬۵۶۷');
      expect(formatNumber(999), '۹۹۹');
      expect(formatNumber(0), '۰');
    });

    test('keeps negatives and trims fraction zeros', () {
      expect(formatNumber(-2500), '-۲٬۵۰۰');
      expect(formatNumber(8.5, decimals: 2), '۸٫۵');
      expect(formatNumber(7.33, decimals: 2), '۷٫۳۳');
      expect(formatNumber(60, decimals: 2), '۶۰');
    });

    test('formats rial amounts without decimals', () {
      expect(formatRial(120000000), '۱۲۰٬۰۰۰٬۰۰۰ ریال');
    });
  });

  group('parseNumber', () {
    test('reads Persian digits and separators', () {
      expect(parseNumber('۱٬۲۳۴٬۵۶۷'), 1234567);
      expect(parseNumber('۸٫۵'), 8.5);
    });

    test('reads latin digits with commas', () {
      expect(parseNumber('1,234,567'), 1234567);
    });

    test('round trip with formatNumber', () {
      for (final int value in <int>[0, 7, 1000, 1234567, 987654321]) {
        expect(parseNumber(formatNumber(value)), value);
      }
    });

    test('keeps negative numbers', () {
      expect(parseNumber('-۲٬۵۰۰'), -2500);
      expect(parseNumber('−2500'), -2500);
    });

    test('returns null for text', () {
      expect(parseNumber(''), isNull);
      expect(parseNumber('abc'), isNull);
      expect(parseNumber('۱۲۳abc'), isNull);
    });

    test('parseInteger and parseDecimal agree', () {
      expect(parseInteger('۱٬۲۰۰'), 1200);
      expect(parseDecimal('۲٫۵۰'), 2.5);
      expect(parseIntegerOrNull(''), isNull);
    });
  });

  group('ThousandsInputFormatter', () {
    TextEditingValue typed(String text) => TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );

    test('adds separators while typing', () {
      const ThousandsInputFormatter formatter = ThousandsInputFormatter();
      final TextEditingValue out =
          formatter.formatEditUpdate(typed(''), typed('1200000'));
      expect(out.text, '۱٬۲۰۰٬۰۰۰');
    });

    test('accepts Persian digits', () {
      const ThousandsInputFormatter formatter = ThousandsInputFormatter();
      final TextEditingValue out =
          formatter.formatEditUpdate(typed(''), typed('۱۲۳۴'));
      expect(out.text, '۱٬۲۳۴');
    });

    test('rejects letters and negative amounts by default', () {
      const ThousandsInputFormatter formatter = ThousandsInputFormatter();
      expect(
        formatter.formatEditUpdate(typed('۱۲'), typed('۱۲a')).text,
        '۱۲',
      );
      expect(
        formatter.formatEditUpdate(typed('۵'), typed('-۵')).text,
        '۵',
      );
    });

    test('keeps a trailing decimal separator for fractional fields', () {
      const ThousandsInputFormatter formatter =
          ThousandsInputFormatter(decimals: 2);
      final TextEditingValue out =
          formatter.formatEditUpdate(typed(''), typed('8.'));
      expect(out.text, '۸٫');
    });
  });
}
