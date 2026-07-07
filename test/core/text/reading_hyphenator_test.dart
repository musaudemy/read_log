// ReadingHyphenator seam specs — the reader "text wrapping" engine. Verifies the
// real hyphenatorx-backed engine injects invisible soft hyphens (U+00AD) at break
// points for ru + en, routes by script, degrades safely (short text / not-loaded),
// caches, and that the Noop default is the identity. Flutter's own layout engine
// does the actual line breaking + justification at those soft-hyphen points.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/text/reading_hyphenator.dart';

void main() {
  // hyphenatorx loads its language patterns from package assets via rootBundle,
  // which needs the test binding initialized.
  TestWidgetsFlutterBinding.ensureInitialized();

  const soft = '­'; // the injected soft-hyphen break opportunity

  // Single long words with multiple interior hyphenation points.
  const ruWord = 'словообразование'; // 16 letters
  const enWord = 'internationalization'; // 20 letters

  group('NoopReadingHyphenator', () {
    test('never ready; returns input unchanged (identity)', () {
      const h = NoopReadingHyphenator();
      expect(h.isReady, isFalse);
      expect(h.hyphenate(ruWord), ruWord);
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
      expect(fresh.hyphenate(ruWord), ruWord);
    });

    test('Russian word gets soft hyphens injected at break points', () {
      final out = h.hyphenate(ruWord);
      expect(out, isNot(ruWord), reason: 'breaks should have been inserted');
      expect(out, contains(soft), reason: 'a soft hyphen at each break point');
      // Stripping the soft hyphens recovers the original word exactly — the model
      // text is never otherwise altered.
      expect(out.replaceAll(soft, ''), ruWord);
    });

    test('English word also hyphenates (en_us patterns, script-routed)', () {
      final out = h.hyphenate(enWord);
      expect(out, contains(soft));
      expect(out.replaceAll(soft, ''), enWord);
    });

    test('text below the min length is left unchanged', () {
      const short = 'короткий'; // < 12 chars → skipped
      expect(h.hyphenate(short), short);
    });

    test('idempotent — the cache returns a stable result', () {
      final a = h.hyphenate(ruWord);
      final b = h.hyphenate(ruWord);
      expect(a, b);
    });
  });
}
