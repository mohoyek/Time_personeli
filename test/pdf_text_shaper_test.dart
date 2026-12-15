import 'package:flutter_test/flutter_test.dart';
import 'package:time_personeli/services/pdf_text_shaper.dart';

String codes(List<int> values) => String.fromCharCodes(values);

void main() {
  test('ZWNJ words shape with correct joined and broken forms', () {
    // اضافه‌کاری: the ZWNJ breaks between final heh and initial keheh.
    expect(
      shapePdfText('اضافه‌کاری'),
      codes(<int>[
        0xFE8D, // ا isolated
        0xFEBF, // ض initial
        0xFE8E, // ا final
        0xFED3, // ف initial
        0xFEEA, // ه final (before ZWNJ)
        0xFB90, // ک initial (after ZWNJ)
        0xFE8E, // ا final
        0xFEAD, // ر isolated
        0xFBFC, // ی isolated
      ]),
    );
    expect(shapePdfText('اضافه‌کاری'), isNot(contains('\u200C')));

    // شب‌کاری has a ZWNJ after beh: beh takes its final form and keheh
    // starts a new group with its initial form.
    expect(
      shapePdfText('شب‌کاری'),
      codes(<int>[
        0xFEB7, // ش initial
        0xFE90, // ب final (before ZWNJ)
        0xFB90, // ک initial (after ZWNJ)
        0xFE8E, // ا final
        0xFEAD, // ر isolated
        0xFBFC, // ی isolated
      ]),
    );

    expect(
      shapePdfText('کمک‌هزینه'),
      codes(<int>[
        0xFB90, // ک initial
        0xFEE4, // م medial
        0xFB91, // ک medial
        0xFEEA, // ه final (before ZWNJ)
        0xFEEB, // ه initial (after ZWNJ)
        0xFEB0, // ز final
        0xFBFE, // ی initial
        0xFEE8, // ن medial
        0xFEEA, // ه final
      ]),
    );
    expect(shapePdfText('کمک‌هزینه'), isNot(contains('\u200C')));
  });

  test('words without ZWNJ keep their contextual forms', () {
    expect(
      shapePdfText('ماموریت'),
      codes(<int>[0xFEE3, 0xFE8E, 0xFEE3, 0xFEEE, 0xFEAD, 0xFBFE, 0xFE96]),
    );
    expect(
      shapePdfText('بیمه'),
      codes(<int>[0xFE91, 0xFBFF, 0xFEE4, 0xFEEA]),
    );
    expect(
      shapePdfText('بازنشستگی'),
      codes(<int>[
        0xFE91,
        0xFE8E,
        0xFEAF,
        0xFEE7,
        0xFEB8,
        0xFEB4,
        0xFE98,
        0xFB95,
        0xFBFD,
      ]),
    );
  });

  test('lam-alef becomes a ligature and ZWNJ prevents joining', () {
    // لام + الف: final ligature after a connecting letter, isolated at start.
    expect(shapePdfText('سلام'), codes(<int>[0xFEB3, 0xFEFC, 0xFEE1]));
    expect(shapePdfText('الا'), codes(<int>[0xFE8D, 0xFEFB]));
    expect(shapePdfText('ل\u200Cا'), codes(<int>[0xFEDD, 0xFE8D]));
  });

  test('non-Arabic text is unchanged', () {
    expect(shapePdfText('ABC 123 - 1404/09/01'), 'ABC 123 - 1404/09/01');
    expect(shapePdfText('۱٬۲۰۰٬۰۰۰ ریال'), isNot(isEmpty));
    expect(shapePdfText(''), '');
  });
}
