// C-S2/C-S4 — the highlight palette (`HighlightColor` + `HighlightPalette.
// paletteColor`), the single day/night-aware color source the swatch row, the
// bookmarks-sheet dots, and the C-S3 render all call.
//
//  * TC-C-PAL-001 — exactly 4 colors (yellow/green/blue/pink), colorId 0..3.
//  * TC-C-PAL-002 — paletteColor is day/night aware (single color source).
//  * TC-C-PAL-003 — an out-of-range colorId clamps/falls back, never throws.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/domain/highlight.dart';

void main() {
  // ---------------------------------------------------------------------------
  // TC-C-PAL-001 — exactly 4 colors, indexed 0..3 in the documented order.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-PAL-001: the palette has exactly 4 colors (yellow/green/blue/pink)',
      () {
    expect(HighlightColor.values.length, 4);
    expect(HighlightColor.count, 4);
    expect(kHighlightColorCount, 4);
    // Single source of truth: HighlightColor.count derives from values.length,
    // and the Flutter-free domain mirror kHighlightColorCount is locked to the
    // enum here — so adding a palette color can never silently leave them out of
    // sync (if it did, this would fail before the literal-4 checks above).
    expect(HighlightColor.count, HighlightColor.values.length);
    expect(kHighlightColorCount, HighlightColor.values.length);
    expect(HighlightColor.values[0], HighlightColor.yellow);
    expect(HighlightColor.values[1], HighlightColor.green);
    expect(HighlightColor.values[2], HighlightColor.blue);
    expect(HighlightColor.values[3], HighlightColor.pink);
    // The default (last-used fallback) is yellow / index 0.
    expect(kDefaultHighlightColorId, 0);
  });

  // ---------------------------------------------------------------------------
  // TC-C-PAL-002 — day/night aware: each colorId differs between a light and a
  // dark reading surface (so the highlight stays legible on dark).
  // ---------------------------------------------------------------------------
  test('TC-C-PAL-002: paletteColor is day/night aware (single color source)',
      () {
    // paper/sepia are light surfaces; night is dark.
    expect(ReadingThemeColors.of(ReadingPalette.paper).isDark, isFalse);
    expect(ReadingThemeColors.of(ReadingPalette.night).isDark, isTrue);

    for (var colorId = 0; colorId < 4; colorId++) {
      final day = HighlightPalette.paletteColor(colorId, ReadingPalette.paper);
      final night =
          HighlightPalette.paletteColor(colorId, ReadingPalette.night);
      expect(
        day,
        isNot(night),
        reason: 'colorId $colorId differs between the day and night surfaces',
      );
      // paper and sepia (both light) resolve to the same light fill.
      expect(
        HighlightPalette.paletteColor(colorId, ReadingPalette.sepia),
        day,
      );
    }
  });

  // ---------------------------------------------------------------------------
  // TC-C-PAL-003 — an out-of-range colorId clamps, never throws.
  // ---------------------------------------------------------------------------
  test('TC-C-PAL-003: an out-of-range colorId clamps/falls back, never throws',
      () {
    final yellow = HighlightPalette.paletteColor(0, ReadingPalette.paper);
    final pink = HighlightPalette.paletteColor(3, ReadingPalette.paper);
    // Below range → clamps to 0 (yellow); above range → clamps to 3 (pink).
    expect(HighlightPalette.paletteColor(-1, ReadingPalette.paper), yellow);
    expect(HighlightPalette.paletteColor(4, ReadingPalette.paper), pink);
    expect(HighlightPalette.paletteColor(99, ReadingPalette.paper), pink);
  });
}
