/// Arabic/Persian text shaping for the PDF output.
///
/// `package:pdf` draws one glyph per code point and its bidi path only
/// reorders text; it does not substitute contextual Arabic forms. This utility
/// converts Persian/Arabic letters to their Unicode presentation forms
/// (isolated, final, initial, medial), respecting ZWNJ (U+200C) as a joining
/// break, and keeps the logical order so `pw.TextDirection.rtl` can apply the
/// bidi algorithm per text run and per table cell.
///
/// Vazirmatn contains all these presentation forms, so glyph subsetting keeps
/// every shaped glyph used on the page.

const int _zwnj = 0x200C;
const int _zwj = 0x200D;

/// Letter code points mapped to `[isolated, final, initial, medial]` forms.
/// Two entries mean the letter connects to the previous letter only; one entry
/// means it does not connect at all (hamza).
const Map<int, List<int>> _forms = <int, List<int>>{
  0x0621: <int>[0xFE80], // hamza
  0x0622: <int>[0xFE81, 0xFE82], // alef with madda
  0x0623: <int>[0xFE83, 0xFE84], // alef with hamza above
  0x0624: <int>[0xFE85, 0xFE86], // waw with hamza
  0x0625: <int>[0xFE87, 0xFE88], // alef with hamza below
  0x0626: <int>[0xFE89, 0xFE8A, 0xFE8B, 0xFE8C], // yeh with hamza
  0x0627: <int>[0xFE8D, 0xFE8E], // alef
  0x0628: <int>[0xFE8F, 0xFE90, 0xFE91, 0xFE92], // beh
  0x0629: <int>[0xFE93, 0xFE94], // teh marbuta
  0x062A: <int>[0xFE95, 0xFE96, 0xFE97, 0xFE98], // teh
  0x062B: <int>[0xFE99, 0xFE9A, 0xFE9B, 0xFE9C], // theh
  0x062C: <int>[0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0], // jeem
  0x062D: <int>[0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4], // hah
  0x062E: <int>[0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8], // khah
  0x062F: <int>[0xFEA9, 0xFEAA], // dal
  0x0630: <int>[0xFEAB, 0xFEAC], // thal
  0x0631: <int>[0xFEAD, 0xFEAE], // reh
  0x0632: <int>[0xFEAF, 0xFEB0], // zain
  0x0633: <int>[0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4], // seen
  0x0634: <int>[0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8], // sheen
  0x0635: <int>[0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC], // sad
  0x0636: <int>[0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0], // dad
  0x0637: <int>[0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4], // tah
  0x0638: <int>[0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8], // zah
  0x0639: <int>[0xFEC9, 0xFECA, 0xFECB, 0xFECC], // ain
  0x063A: <int>[0xFECD, 0xFECE, 0xFECF, 0xFED0], // ghain
  0x0640: <int>[0x0640, 0x0640, 0x0640, 0x0640], // tatweel
  0x0641: <int>[0xFED1, 0xFED2, 0xFED3, 0xFED4], // feh
  0x0642: <int>[0xFED5, 0xFED6, 0xFED7, 0xFED8], // qaf
  0x0643: <int>[0xFED9, 0xFEDA, 0xFEDB, 0xFEDC], // kaf
  0x0644: <int>[0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0], // lam
  0x0645: <int>[0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4], // meem
  0x0646: <int>[0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8], // noon
  0x0647: <int>[0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC], // heh
  0x0648: <int>[0xFEED, 0xFEEE], // waw
  0x0649: <int>[0xFEEF, 0xFEF0], // alef maksura
  0x064A: <int>[0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4], // yeh
  0x0671: <int>[0xFB50, 0xFB51], // alef wasla
  0x0679: <int>[0xFB66, 0xFB67, 0xFB68, 0xFB69], // tteh
  0x067B: <int>[0xFB52, 0xFB53, 0xFB54, 0xFB55], // beeh
  0x067E: <int>[0xFB56, 0xFB57, 0xFB58, 0xFB59], // peh
  0x0686: <int>[0xFB7A, 0xFB7B, 0xFB7C, 0xFB7D], // tcheh
  0x0688: <int>[0xFB88, 0xFB89], // ddal
  0x0691: <int>[0xFB8C, 0xFB8D], // rreh
  0x0698: <int>[0xFB8A, 0xFB8B], // jeh
  0x06A9: <int>[0xFB8E, 0xFB8F, 0xFB90, 0xFB91], // keheh
  0x06AF: <int>[0xFB92, 0xFB93, 0xFB94, 0xFB95], // gaf
  0x06BA: <int>[0xFB9E, 0xFB9F], // noon ghunna
  0x06BE: <int>[0xFBAA, 0xFBAB, 0xFBAC, 0xFBAD], // heh doachashmee
  0x06C0: <int>[0xFBA4, 0xFBA5], // heh with yeh above
  0x06C1: <int>[0xFBA6, 0xFBA7, 0xFBA8, 0xFBA9], // heh goal
  0x06CC: <int>[0xFBFC, 0xFBFD, 0xFBFE, 0xFBFF], // farsi yeh
  0x06D2: <int>[0xFBAE, 0xFBAF], // yeh barree
  0x06D3: <int>[0xFBB0, 0xFBB1], // yeh barree with hamza
};

/// Lam + alef ligatures: `[isolated form, final form]`.
const Map<int, List<int>> _lamAlef = <int, List<int>>{
  0x0622: <int>[0xFEF5, 0xFEF6],
  0x0623: <int>[0xFEF7, 0xFEF8],
  0x0625: <int>[0xFEF9, 0xFEFA],
  0x0627: <int>[0xFEFB, 0xFEFC],
};

bool _isDiacritic(int rune) =>
    (rune >= 0x064B && rune <= 0x065F) ||
    rune == 0x0670 ||
    (rune >= 0x06D6 && rune <= 0x06ED) ||
    (rune >= 0xFC5E && rune <= 0xFC63);

bool _canJoinNext(int rune) {
  final List<int>? forms = _forms[rune];
  return forms != null && forms.length == 4;
}

bool _canConnectPrev(int rune) {
  final List<int>? forms = _forms[rune];
  return forms != null && forms.length >= 2;
}

bool _joinsFromPrev(int? prevRune, int currentRune) =>
    prevRune != null &&
    _canJoinNext(prevRune) &&
    _canConnectPrev(currentRune);

int _nextRelevantIndex(List<int> runes, int from) {
  int index = from;
  while (index < runes.length && _isDiacritic(runes[index])) {
    index++;
  }
  return index;
}

/// Converts Persian/Arabic letters to contextual presentation forms.
///
/// * ZWNJ (U+200C) breaks joining and is removed from the output.
/// * A space, punctuation, digit or Latin character also breaks joining.
/// * Text without Arabic letters is returned unchanged.
String shapePdfText(String input) {
  if (input.isEmpty) return input;
  final List<int> runes = input.runes.toList(growable: false);
  final StringBuffer buffer = StringBuffer();
  int? prevJoinable;
  int index = 0;
  while (index < runes.length) {
    final int rune = runes[index];

    if (rune == _zwnj) {
      // Zero-width non-joiner: break the join and do not draw a glyph.
      prevJoinable = null;
      index++;
      continue;
    }
    if (rune == _zwj) {
      // Zero-width joiner keeps the previous joining state.
      index++;
      continue;
    }
    if (_isDiacritic(rune)) {
      buffer.writeCharCode(rune);
      index++;
      continue;
    }

    final List<int>? forms = _forms[rune];
    if (forms == null) {
      buffer.writeCharCode(rune);
      prevJoinable = null;
      index++;
      continue;
    }

    // Lam + alef becomes one ligature glyph.
    if (rune == 0x0644) {
      final int nextIndex = _nextRelevantIndex(runes, index + 1);
      if (nextIndex < runes.length) {
        final List<int>? ligature = _lamAlef[runes[nextIndex]];
        if (ligature != null) {
          final bool joinsPrev = _joinsFromPrev(prevJoinable, rune);
          buffer.writeCharCode(joinsPrev ? ligature[1] : ligature[0]);
          prevJoinable = null;
          index = nextIndex + 1;
          continue;
        }
      }
    }

    bool joinsNext = false;
    final int nextIndex = _nextRelevantIndex(runes, index + 1);
    if (nextIndex < runes.length) {
      final int nextRune = runes[nextIndex];
      joinsNext =
          _canJoinNext(rune) && _forms.containsKey(nextRune) &&
              _canConnectPrev(nextRune);
    }
    final bool joinsPrev = _joinsFromPrev(prevJoinable, rune);

    final int formIndex;
    if (forms.length == 4) {
      if (joinsPrev && joinsNext) {
        formIndex = 3; // medial
      } else if (joinsPrev) {
        formIndex = 1; // final
      } else if (joinsNext) {
        formIndex = 2; // initial
      } else {
        formIndex = 0; // isolated
      }
    } else if (forms.length == 2) {
      formIndex = joinsPrev ? 1 : 0;
    } else {
      formIndex = 0;
    }
    buffer.writeCharCode(forms[formIndex]);
    prevJoinable = _canJoinNext(rune) ? rune : null;
    index++;
  }
  return buffer.toString();
}
