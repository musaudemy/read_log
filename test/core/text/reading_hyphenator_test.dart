// ReadingHyphenator seam specs — the reader "text wrapping" engine. Verifies the
// real hyphenatorx-backed engine produces width-fitted REAL-hyphen breaks for ru +
// en, routes by script, degrades safely (short text / bad width / not-loaded), and
// that the Noop default is the identity.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/text/reading_hyphenator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const style = TextStyle(fontSize: 20);
  // Single long words (no spaces) that MUST break mid-word on a narrow column —
  // so a real hyphen is the only way to wrap them.
  const ruWord = 'словообразование'; // 16 letters
  const enWord = 'internationalization'; // 20 letters

  // The laid-out width of [text] at [style] — so the "narrow column" widths below
  // are a fraction of the REAL measured width (font-metric-independent; the
  // headless test font measures Latin and Cyrillic glyphs differently).
  double measure(String text) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

  group('NoopReadingHyphenator', () {
    test('never ready; returns input unchanged (identity)', () {
      const h = NoopReadingHyphenator();
      expect(h.isReady, isFalse);
      expect(h.wrapHyphenated(ruWord, style, 60), ruWord);
    });
  });

  group('HyphenatorxReadingHyphenator', () {
    late HyphenatorxReadingHyphenator h;

    setUp(() async {
      h = HyphenatorxReadingHyphenator();
      await h.load();
    });

    test('loads ru + en_us patterns → isReady', () {
      expect(h.isReady, isTrue);
    });

    test('before load → not ready and identity (degrade until loaded)', () {
      final fresh = HyphenatorxReadingHyphenator();
      expect(fresh.isReady, isFalse);
      expect(fresh.wrapHyphenated(ruWord, style, 60), ruWord);
    });

    test('Russian word breaks with a REAL hyphen + newline on a narrow column',
        () {
      // A third of the word's measured width → it must break into ~3 lines.
      final out = h.wrapHyphenated(ruWord, style, measure(ruWord) / 3);
      expect(out, isNot(ruWord), reason: 'it should have wrapped');
      expect(out, contains('-'), reason: 'a real hyphen at the break');
      expect(out, contains('\n'), reason: 'hard line breaks');
      expect(
        out,
        isNot(contains('­')),
        reason: 'no stray soft hyphens leak into the rendered string',
      );
    });

    test('English word also hyphenates (en_us patterns, script-routed)', () {
      final out = h.wrapHyphenated(enWord, style, measure(enWord) / 3);
      expect(out, contains('-'));
    });

    test('a column wide enough to fit adds no hyphen', () {
      final out = h.wrapHyphenated(ruWord, style, measure(ruWord) * 2);
      expect(out, isNot(contains('-')));
    });

    test('text below the min length is left unchanged', () {
      const short = 'короткий'; // < 12 chars → skipped
      expect(h.wrapHyphenated(short, style, 40), short);
    });

    test('non-finite / non-positive width returns input unchanged', () {
      expect(h.wrapHyphenated(ruWord, style, double.infinity), ruWord);
      expect(h.wrapHyphenated(ruWord, style, 0), ruWord);
      expect(h.wrapHyphenated(ruWord, style, -10), ruWord);
    });

    test('idempotent — the cache returns a stable result', () {
      final a = h.wrapHyphenated(ruWord, style, 80);
      final b = h.wrapHyphenated(ruWord, style, 80);
      expect(a, b);
    });
  });
}
