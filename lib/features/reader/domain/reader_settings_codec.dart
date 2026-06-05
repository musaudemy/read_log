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
  });

  /// Stored font scale (encodes the size step — see [ReaderSettingsCodec]).
  final double fontScale;

  /// `'serif'` | `'sans'`.
  final String fontFamily;

  /// The folded palette token (`'paper'` | `'sepia'` | `'night'` |
  /// `'night|paper'` | `'night|sepia'`) — see [ReaderSettingsCodec].
  final String themeMode;

  /// `'none'` | `'locked'`.
  final String orientationLock;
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
///  * **orientationLock** ⇄ `'locked'` vs anything else (`'none'`).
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

  static const String _lockedToken = 'locked';

  /// Decodes the resolved sp-r1 storage row into reader design tokens.
  static ReaderSettings decode(ResolvedReaderSettings r) => ReaderSettings(
        palette: _decodePalette(r.themeMode),
        dayPalette: _decodeDayPalette(r.themeMode),
        fontFamily: _decodeFamily(r.fontFamily),
        fontSizeStep: _decodeStep(r.fontScale),
        orientationLock: r.orientationLock == _lockedToken,
      );

  /// Encodes reader design tokens into the four flat storage fields.
  static ReaderSettingsFields encode(ReaderSettings s) => ReaderSettingsFields(
        fontScale: _scaleForStep[s.fontSizeStep]!,
        fontFamily: s.fontFamily == ReadingFontFamily.sans ? 'sans' : 'serif',
        themeMode: _encodePalette(s),
        orientationLock: s.orientationLock ? _lockedToken : 'none',
      );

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
