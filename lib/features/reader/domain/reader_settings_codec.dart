import '../../../core/database/daos/reader_settings_dao.dart';
import '../../../core/theme/reading_theme.dart';
import 'reader_settings.dart';

/// The flat token values the reader writes to the sp-r1 `ReaderSettings`
/// storage — `(fontScale, fontFamily, themeMode, orientationLock)`, exactly the
/// four nullable columns C5 froze. A plain value object (no Drift import) so the
/// codec stays pure and `domain` never sees a `Companion` (AC-R19); the data
/// layer turns this into the actual Drift companion.
class ReaderSettingsFields {
  const ReaderSettingsFields({
    required this.fontScale,
    required this.fontFamily,
    required this.themeMode,
    required this.orientationLock,
    required this.readingMargin,
    required this.fontWeight,
    required this.lineSpacing,
  });

  /// Stored font scale (encodes the size step — see [ReaderSettingsCodec]).
  final double fontScale;

  /// `'serif'` | `'sans'`.
  final String fontFamily;

  /// The folded palette token (`'paper'` | `'sepia'` | `'night'` |
  /// `'night|paper'` | `'night|sepia'`) — see [ReaderSettingsCodec].
  final String themeMode;

  /// The forced-orientation token — `'auto'` | `'portrait'` | `'landscape'`
  /// (reader-fixes Task 7). The legacy sp-r1 vocabulary was `'none'`/`'locked'`;
  /// the codec decodes those (and any unknown) to `auto` and **never** emits
  /// them again. The storage *column* is still the v3 `orientationLock TEXT`
  /// (no schema change — only the value vocabulary changed).
  final String orientationLock;

  /// The reading-margin token — `'none'` | `'small'` | `'medium'` | `'large'`
  /// (reader-polish-2 v4 `readingMargin TEXT` column). The codec decodes any
  /// unknown/empty token to `none` (AC-P4 default) and only ever emits one of
  /// the four tokens.
  final String readingMargin;

  /// The font-weight token — `'light'` | `'regular'` | `'medium'` | `'semibold'`
  /// (reader-display-2 v7 `fontWeight TEXT` column). The codec decodes any
  /// unknown/empty token to `regular` (the default) and only ever emits one of
  /// the four tokens.
  final String fontWeight;

  /// The line-spacing token — `'tight'` | `'normal'` | `'relaxed'` | `'loose'`
  /// (reader-display-2 v7 `lineSpacing TEXT` column). The codec decodes any
  /// unknown/empty token to `normal` (the default) and only ever emits one of
  /// the four tokens.
  final String lineSpacing;
}

/// Translates between the reader's design-token [ReaderSettings] and the frozen
/// sp-r1 storage tokens ([ResolvedReaderSettings] / [ReaderSettingsFields]).
///
/// sp-r6 introduces no schema change (C5 froze the columns); this codec is the
/// **single home** of the lossy mapping:
///
///  * **palette + remembered day palette** ⇄ the one `themeMode` string. A
///    light palette stores its own name (`'paper'`/`'sepia'`). Night stores
///    `'night|<dayPalette>'` so the day↔night toggle remembers which light
///    palette to return to — all in the single column (no new column needed).
///    Legacy `'day'`/`'system'` tokens (sp-r1 defaults) decode to `paper`.
///  * **fontSizeStep** ⇄ the `fontScale` double, via a fixed per-step scale
///    table (round-trips exactly; an unknown scale snaps to the nearest step).
///  * **fontFamily** ⇄ `'serif'`/`'sans'` (identity; unknown → serif).
///  * **orientation** ⇄ `'auto'` / `'portrait'` / `'landscape'` in the same
///    `orientationLock TEXT` column (reader-fixes Task 7 / AC-7C). The legacy
///    sp-r1 tokens `'none'` **and** `'locked'` — and any unknown token — decode
///    to `auto` (old "lock to current" has no faithful enum equivalent); encode
///    only ever emits the three new tokens.
///  * **readingMargin** ⇄ `'none'` / `'small'` / `'medium'` / `'large'` in the
///    v4 `readingMargin TEXT` column (reader-polish-2 AC-P3). Any unknown/empty
///    token decodes to `none` (the AC-P4 default); encode only ever emits one of
///    the four tokens.
///  * **fontWeight** ⇄ `'light'` / `'regular'` / `'medium'` / `'semibold'` in the
///    v7 `fontWeight TEXT` column (reader-display-2). Any unknown/empty token
///    decodes to `regular` (the default); encode only ever emits one of the four.
///  * **lineSpacing** ⇄ `'tight'` / `'normal'` / `'relaxed'` / `'loose'` in the
///    v7 `lineSpacing TEXT` column (reader-display-2). Any unknown/empty token
///    decodes to `normal` (the default); encode only ever emits one of the four.
abstract final class ReaderSettingsCodec {
  const ReaderSettingsCodec._();

  /// The stored `fontScale` for each size step (design-spec C.3 sizes / the
  /// `md` default = 1.0). Monotonic so "nearest" decoding is well-defined.
  static const Map<ReadingFontSizeStep, double> _scaleForStep = {
    ReadingFontSizeStep.xs: 0.8,
    ReadingFontSizeStep.sm: 0.9,
    ReadingFontSizeStep.md: 1.0,
    ReadingFontSizeStep.lg: 1.1,
    ReadingFontSizeStep.xl: 1.25,
    ReadingFontSizeStep.xxl: 1.45,
  };

  /// The forward orientation tokens (reader-fixes Task 7). Encode emits only
  /// these; decode maps everything else (incl. the legacy `'none'`/`'locked'`)
  /// to `auto`.
  static const String _orientationAuto = 'auto';
  static const String _orientationPortrait = 'portrait';
  static const String _orientationLandscape = 'landscape';

  /// The reading-margin tokens (reader-polish-2 v4). Encode emits only these;
  /// decode maps anything else (incl. `''`/unknown) to `none` (AC-P4 default).
  static const String _marginNone = 'none';
  static const String _marginSmall = 'small';
  static const String _marginMedium = 'medium';
  static const String _marginLarge = 'large';

  /// The font-weight tokens (reader-display-2 v7). Encode emits only these;
  /// decode maps anything else (incl. `''`/unknown) to `regular` (the default).
  static const String _weightLight = 'light';
  static const String _weightRegular = 'regular';
  static const String _weightMedium = 'medium';
  static const String _weightSemibold = 'semibold';

  /// The line-spacing tokens (reader-display-2 v7; `compact` added later, no
  /// schema bump — the column is free-text TEXT). Encode emits only these;
  /// decode maps anything else (incl. `''`/unknown) to `normal` (the default).
  static const String _spacingCompact = 'compact';
  static const String _spacingTight = 'tight';
  static const String _spacingNormal = 'normal';
  static const String _spacingRelaxed = 'relaxed';
  static const String _spacingLoose = 'loose';

  /// Decodes the resolved sp-r1 storage row into reader design tokens.
  static ReaderSettings decode(ResolvedReaderSettings r) => ReaderSettings(
        palette: _decodePalette(r.themeMode),
        dayPalette: _decodeDayPalette(r.themeMode),
        fontFamily: _decodeFamily(r.fontFamily),
        fontSizeStep: _decodeStep(r.fontScale),
        orientation: _decodeOrientation(r.orientationLock),
        readingMargin: _decodeMargin(r.readingMargin),
        fontWeight: _decodeFontWeight(r.fontWeight),
        lineSpacing: _decodeLineSpacing(r.lineSpacing),
      );

  /// Encodes reader design tokens into the flat storage fields.
  static ReaderSettingsFields encode(ReaderSettings s) => ReaderSettingsFields(
        fontScale: _scaleForStep[s.fontSizeStep]!,
        fontFamily: s.fontFamily == ReadingFontFamily.sans ? 'sans' : 'serif',
        themeMode: _encodePalette(s),
        orientationLock: _encodeOrientation(s.orientation),
        readingMargin: _encodeMargin(s.readingMargin),
        fontWeight: _encodeFontWeight(s.fontWeight),
        lineSpacing: _encodeLineSpacing(s.lineSpacing),
      );

  // ---- orientation ⇄ orientationLock token ----------------------------------

  static String _encodeOrientation(ReaderOrientation o) {
    switch (o) {
      case ReaderOrientation.auto:
        return _orientationAuto;
      case ReaderOrientation.portrait:
        return _orientationPortrait;
      case ReaderOrientation.landscape:
        return _orientationLandscape;
    }
  }

  /// Decodes the stored orientation token. The new tokens round-trip; **any
  /// other** token — including the legacy sp-r1 `'none'` and `'locked'` and the
  /// `''`/unknown case — decodes to [ReaderOrientation.auto] (AC-7C). The old
  /// "lock to current" lock has no faithful enum equivalent, so it degrades to
  /// the safe default rather than corrupting.
  static ReaderOrientation _decodeOrientation(String token) {
    switch (token) {
      case _orientationPortrait:
        return ReaderOrientation.portrait;
      case _orientationLandscape:
        return ReaderOrientation.landscape;
      // 'auto', the legacy 'none'/'locked', '' and anything unknown → auto.
      default:
        return ReaderOrientation.auto;
    }
  }

  // ---- reading margin ⇄ readingMargin token ---------------------------------

  static String _encodeMargin(ReadingMargin m) {
    switch (m) {
      case ReadingMargin.none:
        return _marginNone;
      case ReadingMargin.small:
        return _marginSmall;
      case ReadingMargin.medium:
        return _marginMedium;
      case ReadingMargin.large:
        return _marginLarge;
    }
  }

  /// Decodes the stored margin token. The four tokens round-trip; **any other**
  /// token — `''` and anything unknown — decodes to [ReadingMargin.none] (the
  /// AC-P4 default; a legacy v3 row that never had the column reads `'none'` via
  /// the SQL column default anyway, so this also covers any odd stored value).
  static ReadingMargin _decodeMargin(String token) {
    switch (token) {
      case _marginSmall:
        return ReadingMargin.small;
      case _marginMedium:
        return ReadingMargin.medium;
      case _marginLarge:
        return ReadingMargin.large;
      // 'none', '' and anything unknown → none (AC-P4 default).
      default:
        return ReadingMargin.none;
    }
  }

  // ---- font weight ⇄ fontWeight token ---------------------------------------

  static String _encodeFontWeight(ReadingFontWeight w) {
    switch (w) {
      case ReadingFontWeight.light:
        return _weightLight;
      case ReadingFontWeight.regular:
        return _weightRegular;
      case ReadingFontWeight.medium:
        return _weightMedium;
      case ReadingFontWeight.semibold:
        return _weightSemibold;
    }
  }

  /// Decodes the stored font-weight token. The four tokens round-trip; **any
  /// other** token — `''` (a legacy row predating the column) and anything
  /// unknown — decodes to [ReadingFontWeight.regular] (the default).
  static ReadingFontWeight _decodeFontWeight(String token) {
    switch (token) {
      case _weightLight:
        return ReadingFontWeight.light;
      case _weightMedium:
        return ReadingFontWeight.medium;
      case _weightSemibold:
        return ReadingFontWeight.semibold;
      // 'regular', '' and anything unknown → regular (the default).
      default:
        return ReadingFontWeight.regular;
    }
  }

  // ---- line spacing ⇄ lineSpacing token -------------------------------------

  static String _encodeLineSpacing(ReadingLineSpacing s) {
    switch (s) {
      case ReadingLineSpacing.compact:
        return _spacingCompact;
      case ReadingLineSpacing.tight:
        return _spacingTight;
      case ReadingLineSpacing.normal:
        return _spacingNormal;
      case ReadingLineSpacing.relaxed:
        return _spacingRelaxed;
      case ReadingLineSpacing.loose:
        return _spacingLoose;
    }
  }

  /// Decodes the stored line-spacing token. The four tokens round-trip; **any
  /// other** token — `''` (a legacy row predating the column) and anything
  /// unknown — decodes to [ReadingLineSpacing.normal] (the default).
  static ReadingLineSpacing _decodeLineSpacing(String token) {
    switch (token) {
      case _spacingCompact:
        return ReadingLineSpacing.compact;
      case _spacingTight:
        return ReadingLineSpacing.tight;
      case _spacingRelaxed:
        return ReadingLineSpacing.relaxed;
      case _spacingLoose:
        return ReadingLineSpacing.loose;
      // 'normal', '' and anything unknown → normal (the default).
      default:
        return ReadingLineSpacing.normal;
    }
  }

  // ---- palette ⇄ themeMode --------------------------------------------------

  static String _encodePalette(ReaderSettings s) {
    switch (s.palette) {
      case ReadingPalette.paper:
        return 'paper';
      case ReadingPalette.sepia:
        return 'sepia';
      case ReadingPalette.night:
        return 'night|${_paletteName(s.dayPalette)}';
    }
  }

  static String _paletteName(ReadingPalette p) =>
      p == ReadingPalette.sepia ? 'sepia' : 'paper';

  static ReadingPalette _decodePalette(String token) {
    final head = token.split('|').first;
    switch (head) {
      case 'sepia':
        return ReadingPalette.sepia;
      case 'night':
        return ReadingPalette.night;
      // 'paper' and the sp-r1 legacy 'day'/'system' defaults all read as paper.
      default:
        return ReadingPalette.paper;
    }
  }

  static ReadingPalette _decodeDayPalette(String token) {
    final parts = token.split('|');
    if (parts.first == 'night' && parts.length > 1) {
      return parts[1] == 'sepia' ? ReadingPalette.sepia : ReadingPalette.paper;
    }
    // For a light active palette, the day palette IS the active one.
    final active = _decodePalette(token);
    return active == ReadingPalette.night ? ReadingPalette.paper : active;
  }

  // ---- family ---------------------------------------------------------------

  static ReadingFontFamily _decodeFamily(String token) =>
      token == 'sans' ? ReadingFontFamily.sans : ReadingFontFamily.serif;

  // ---- size step ⇄ fontScale ------------------------------------------------

  static ReadingFontSizeStep _decodeStep(double scale) {
    ReadingFontSizeStep best = ReadingTokens.defaultStep;
    double bestDelta = double.infinity;
    _scaleForStep.forEach((step, value) {
      final delta = (value - scale).abs();
      if (delta < bestDelta) {
        bestDelta = delta;
        best = step;
      }
    });
    return best;
  }
}
