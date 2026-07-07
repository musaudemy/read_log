import 'dart:collection';

import 'package:hyphenatorx/hyphenatorx.dart';

/// The reader body-hyphenation seam (the "text wrapping" feature).
///
/// **What it does / the core idea.** The reader renders body paragraphs
/// **justified**, and to let Flutter break long words cleanly it injects an
/// invisible **soft hyphen** (`U+00AD`) at each valid hyphenation point. Flutter's
/// own line breaker then breaks at those points (rendering a real hyphen glyph at
/// the break) and **justifies** each line edge-to-edge — so the column fills with
/// no ragged right gap and no whitespace "rivers" (rivers come from justify
/// *without* break points; hyphenation supplies them).
///
/// **Why injection, not a custom wrap.** An earlier version pre-wrapped each
/// paragraph with `hyphenatorx`'s width-aware `wrap()` (real `-` + hard `\n`)
/// inside a `LayoutBuilder`. That measured every syllable with a `TextPainter`
/// **synchronously during layout** for every visible paragraph (the first-open
/// freeze / "junk") and filled lines worse than Flutter's own engine (the right
/// gap). Soft-hyphen injection is pure pattern work — **no `TextPainter`, no
/// width input** — so it is cheap, width-independent (cacheable per `(lang,text)`),
/// and hands all line-breaking + justification back to Flutter.
///
/// **Lifecycle.** An app-singleton, registered in `get_it` and loaded once at
/// startup (post-`runApp`, init-isolated like `armReminders`). Injected as a
/// **render-only** dependency into the node view — NEVER stored in `ReaderState`
/// (it is a stateful cache holder, not value-comparable).
///
/// **Always safe to call.** Until the patterns finish loading, and whenever
/// hyphenation does not apply (text too short, or an internal error), [hyphenate]
/// returns its input **unchanged** — the reader degrades to plain justified text,
/// never blocking a frame and never crashing.
abstract class ReadingHyphenator {
  /// Whether the language patterns are loaded. Callers may use this to skip work,
  /// but [hyphenate] is always safe to call regardless.
  bool get isReady;

  /// Returns [text] with invisible soft hyphens (`U+00AD`) inserted at every valid
  /// break point, using the patterns for the text's dominant script (Cyrillic →
  /// `ru`, otherwise `en_us`).
  ///
  /// Returns [text] **unchanged** when not [isReady], when the text is too short to
  /// be worth hyphenating, or on any internal error. Results are memoised in a
  /// bounded cache keyed by `(language, text)` — width-independent, so a re-scroll
  /// or a font/margin change reuses the same cached string (the AC-PERF path).
  String hyphenate(String text);
}

/// The no-op hyphenator: identity. The test/degrade default and the value the
/// reader uses until the real patterns finish loading (so the first frames render
/// plain justified text, never blocked on an async asset load).
class NoopReadingHyphenator implements ReadingHyphenator {
  const NoopReadingHyphenator();

  @override
  bool get isReady => false;

  @override
  String hyphenate(String text) => text;
}

/// The real [ReadingHyphenator], backed by `hyphenatorx`.
///
/// Loads the `ru` + `en_us` Liang/TeX patterns once ([load]) and routes each
/// paragraph to one of them by **dominant script** (a paragraph-level choice — a
/// minority-script word simply isn't matched by the other language's patterns, so
/// it is left intact rather than mis-hyphenated; mixed-language books are safe).
/// `hyphenatorx`'s own `minWordLength`/`minLetterCount` (5/3) skip short words, and
/// its default insertion `symbol` is the soft hyphen `U+00AD`.
class HyphenatorxReadingHyphenator implements ReadingHyphenator {
  HyphenatorxReadingHyphenator({int maxCacheEntries = 1024})
      : _maxCacheEntries = maxCacheEntries;

  Hyphenator? _ru;
  Hyphenator? _en;

  /// The bounded LRU of soft-hyphenated paragraphs (insertion-ordered; a hit
  /// promotes the key to most-recent; the oldest is evicted past
  /// [_maxCacheEntries]). Keyed by `lang|text` — width-independent.
  final LinkedHashMap<String, String> _cache = LinkedHashMap<String, String>();
  final int _maxCacheEntries;

  /// Paragraphs shorter than this are never hyphenated (not worth the work).
  static const int _minTextLength = 12;

  @override
  bool get isReady => _ru != null && _en != null;

  /// Loads both language patterns. Safe to call once at startup; on failure the
  /// hyphenator stays not-ready and [hyphenate] degrades to identity.
  Future<void> load() async {
    final ru = await Hyphenator.loadAsyncByAbbr('ru');
    final en = await Hyphenator.loadAsyncByAbbr('en_us');
    _ru = ru;
    _en = en;
  }

  @override
  String hyphenate(String text) {
    if (!isReady || text.length < _minTextLength) {
      return text;
    }

    final hyphenator = _pickByScript(text);
    final langTag = identical(hyphenator, _ru) ? 'ru' : 'en';
    final key = '$langTag|$text';

    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // promote (most-recently used)
      return cached;
    }

    String hyphenated;
    try {
      // `hyphenateText` inserts the soft-hyphen `symbol` (U+00AD by default) at
      // each break point — pure pattern work, no TextPainter / width.
      hyphenated = hyphenator.hyphenateText(text);
    } catch (_) {
      hyphenated = text;
    }

    _cache[key] = hyphenated;
    if (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first); // evict the oldest
    }
    return hyphenated;
  }

  /// Picks the `ru` patterns when the text is Cyrillic-dominant, else `en_us`.
  Hyphenator _pickByScript(String text) {
    var cyrillic = 0;
    var latin = 0;
    for (final rune in text.runes) {
      if (rune >= 0x0400 && rune <= 0x04FF) {
        cyrillic++;
      } else if ((rune >= 0x41 && rune <= 0x5A) ||
          (rune >= 0x61 && rune <= 0x7A)) {
        latin++;
      }
    }
    return cyrillic > 0 && cyrillic >= latin ? _ru! : _en!;
  }
}
