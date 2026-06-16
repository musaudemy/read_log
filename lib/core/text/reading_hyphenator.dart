import 'dart:collection';

import 'package:flutter/widgets.dart';
import 'package:hyphenatorx/hyphenatorx.dart';

/// The reader body-hyphenation seam (the "text wrapping" feature).
///
/// **Why this exists / the core constraint.** The reader renders body paragraphs
/// **ragged-right** (no full-justify), and to break a long word cleanly it inserts
/// a **real `-`** at the chosen break point. A naive soft hyphen (`U+00AD`) does
/// NOT work on Android: an empirical probe (and flutter/flutter#18443, still open)
/// confirmed Flutter breaks at the soft hyphen but paints **no hyphen glyph**. So
/// width-aware breaking with a real hyphen is required — exactly what
/// `hyphenatorx`'s `wrap()` produces (the `\n`-broken, `-`-hyphenated string fitted
/// to a given width).
///
/// **Lifecycle.** An app-singleton, registered in `get_it` and loaded once at
/// startup (post-`runApp`, init-isolated like `armReminders`). It is injected as a
/// **render-only** dependency into the node view — NEVER stored in `ReaderState`
/// (it is a stateful cache holder, not value-comparable; putting it in an
/// `Equatable` state would break equality or lie in `props`).
///
/// **Always safe to call.** Until the language patterns finish loading, and
/// whenever hyphenation does not apply (text too short, a non-finite width, or an
/// internal error), [wrapHyphenated] returns its input **unchanged** — the reader
/// degrades to plain ragged-right text, never blocking a frame and never crashing.
abstract class ReadingHyphenator {
  /// Whether the language patterns are loaded. Callers may use this to skip work,
  /// but [wrapHyphenated] is always safe to call regardless.
  bool get isReady;

  /// Returns [text] re-wrapped to [maxWidth] with real hyphens + hard line breaks,
  /// using the patterns for the text's dominant script (Cyrillic → `ru`, otherwise
  /// `en_us`), measured with [style].
  ///
  /// Returns [text] **unchanged** when not [isReady], when [maxWidth] is not finite
  /// or not positive, when the text is too short to be worth hyphenating, or on any
  /// internal error. Results are memoised in a bounded cache keyed by
  /// `(language, fontSize, rounded width, text)` so a lazy-list re-scroll over the
  /// same paragraph at the same width is allocation-cheap (the AC-PERF path).
  String wrapHyphenated(String text, TextStyle style, double maxWidth);
}

/// The no-op hyphenator: identity. The test/degrade default and the value the
/// reader uses until the real patterns finish loading (so the first frames render
/// plain ragged-right, never blocked on an async asset load).
class NoopReadingHyphenator implements ReadingHyphenator {
  const NoopReadingHyphenator();

  @override
  bool get isReady => false;

  @override
  String wrapHyphenated(String text, TextStyle style, double maxWidth) => text;
}

/// The real [ReadingHyphenator], backed by `hyphenatorx`.
///
/// Loads the `ru` + `en_us` Liang/TeX patterns once ([load]) and routes each
/// paragraph to one of them by **dominant script** (a paragraph-level choice — a
/// minority-script word simply isn't matched by the other language's patterns, so
/// it is left intact rather than mis-hyphenated; mixed-language books are safe).
/// `hyphenatorx`'s own `minWordLength`/`minLetterCount` (5/3) skip short words.
class HyphenatorxReadingHyphenator implements ReadingHyphenator {
  HyphenatorxReadingHyphenator({int maxCacheEntries = 512})
      : _maxCacheEntries = maxCacheEntries;

  Hyphenator? _ru;
  Hyphenator? _en;

  /// The bounded LRU of wrapped results (insertion-ordered; a hit promotes the key
  /// to most-recent; the oldest is evicted past [_maxCacheEntries]).
  final LinkedHashMap<String, String> _cache = LinkedHashMap<String, String>();
  final int _maxCacheEntries;

  /// Paragraphs shorter than this are never hyphenated (not worth a `wrap()`).
  static const int _minTextLength = 12;

  @override
  bool get isReady => _ru != null && _en != null;

  /// Loads both language patterns. Safe to call once at startup; on failure the
  /// hyphenator stays not-ready and [wrapHyphenated] degrades to identity.
  Future<void> load() async {
    final ru = await Hyphenator.loadAsyncByAbbr('ru');
    final en = await Hyphenator.loadAsyncByAbbr('en_us');
    _ru = ru;
    _en = en;
  }

  @override
  String wrapHyphenated(String text, TextStyle style, double maxWidth) {
    if (!isReady ||
        !maxWidth.isFinite ||
        maxWidth <= 0 ||
        text.length < _minTextLength) {
      return text;
    }

    final hyphenator = _pickByScript(text);
    final langTag = identical(hyphenator, _ru) ? 'ru' : 'en';
    final key = '$langTag|${style.fontSize}|${maxWidth.round()}|$text';

    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // promote (most-recently used)
      return cached;
    }

    String wrapped;
    try {
      wrapped = hyphenator.wrap(Text(text), style, maxWidth).textStr;
    } catch (_) {
      // Any measurement/wrap failure degrades to the original text.
      wrapped = text;
    }

    _cache[key] = wrapped;
    if (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first); // evict the oldest
    }
    return wrapped;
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
