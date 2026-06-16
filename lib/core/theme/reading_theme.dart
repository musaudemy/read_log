import 'package:flutter/material.dart';

/// Reading-canvas tokens for the FB2 reader (design-spec Part C).
///
/// **Why a separate token family (not the app `ColorScheme`)?** The app chrome
/// stays on the indigo-seed M3 light/dark scheme. A long-form **reading canvas**
/// needs its own palettes (warm paper, sepia, true night) and a dedicated
/// **reading type scale** (serif & sans at six discrete size steps) that the M3
/// ramp does not model. These live here, isolated from the app-chrome theme
/// files, and are exposed as a [ThemeExtension] ([ReadingThemeColors]) plus a
/// constants holder ([ReadingTokens]) and a resolver ([ReadingTextStyles]) — so
/// the reader resolves them exactly like `AppSemanticColors` and never writes a
/// raw color/size literal (tokens-only conformance rule).
///
/// All hex values are vetted for ≥ 7:1 body-text contrast (WCAG AAA body) on
/// their background (AC-CONTENT-LEGIBLE); secondary text ≥ 4.5:1 (AA).

/// The three reading-canvas palettes (design-spec C.2). `paper`/`sepia` are the
/// two "light" reading surfaces; `night` is the true-dark one.
enum ReadingPalette { paper, sepia, night }

/// The two reading font families (design-spec C.3). Bundled fonts are out of
/// scope for MVP — platform stacks are used via `fontFamilyFallback`.
enum ReadingFontFamily { serif, sans }

/// The six discrete reading font-size steps (design-spec C.3). [md] is the
/// default ([ReadingTokens.defaultStep]).
enum ReadingFontSizeStep { xs, sm, md, lg, xl, xxl }

/// The reader's body **font weight** knob (reader-display-2): the BASE weight the
/// body prose renders at, decoupled from the size step. Maps to a concrete
/// [FontWeight] via [ReadingTokens.fontWeightValue]. Default [regular] (`w400`).
///
/// A framework-free *vocabulary* enum; the actual [FontWeight] is resolved in one
/// place ([ReadingTokens]) so the four steps are clearly distinct and a `<strong>`
/// run can stay reliably bolder than ANY chosen base (see
/// [ReadingTokens.strongWeightFor]). Persisted per-book + global default like the
/// other reader settings (an additive v6→v7 `ReaderSettings.fontWeight` column).
enum ReadingFontWeight {
  /// `w300` — the lightest base.
  light,

  /// `w400` — the default base (matches the prior hard-coded body weight).
  regular,

  /// `w500` — a medium base.
  medium,

  /// `w600` — a semibold base.
  semibold,
}

/// The reader's **line spacing** (space between lines) knob (reader-display-2):
/// the body prose line-height (leading) override, decoupled from the size step.
/// Maps to a `height` multiplier via [ReadingTokens.lineHeightFor]. Default
/// [normal] (≈ the prior per-step body leading).
///
/// A framework-free vocabulary enum; the multiplier lives in one place
/// ([ReadingTokens]) so the four steps are clearly distinct. Applied to the prose
/// body roles only (headings/subtitle keep their own structural leading).
/// Persisted per-book + global default (an additive v6→v7
/// `ReaderSettings.lineSpacing` column).
enum ReadingLineSpacing {
  /// The tightest leading (`1.05×` — as tight as other reading apps; below the
  /// former `tight` floor). The smallest step, listed first.
  compact,

  /// A tight leading (`1.25×`).
  tight,

  /// The default leading (`1.45×` — book-like, ≈ the prior body height).
  normal,

  /// A relaxed leading (`1.7×`).
  relaxed,

  /// The loosest leading (`1.95×`).
  loose,
}

/// The body paragraph text alignment — the **single, one-line-flippable** body
/// alignment knob (fb2-rich-formatting Round 2 / AC-F1 / AC-F1b).
///
/// Now **[TextAlign.start] (ragged-right)** — the "text wrapping" feature.
/// Full-justify opened "rivers" of whitespace on a narrow Cyrillic column
/// (Flutter has no native hyphenation, and an empirical probe confirmed it paints
/// **no** glyph at a `U+00AD` soft break on Android — flutter/flutter#18443). So
/// the body now reads ragged-right (no rivers) and a plain paragraph additionally
/// breaks long words with a **real** hyphen via the width-aware
/// `ReadingHyphenator` seam (see `_ParagraphView`). Flipping this one line back to
/// `justify` would reintroduce the rivers.
///
/// Applied ONLY to the `body` role (the structural roles — cite/epigraph/author/
/// subtitle/scene-break/heading/verse — keep their own deliberate alignment).
const TextAlign kBodyTextAlign = TextAlign.start;

/// The role a resolved reading [TextStyle] plays in the canvas (design-spec
/// C.3 + fb2-rich-formatting Round 1). Each role derives its size/weight/style
/// from the active body step.
enum ReadingTextRole {
  /// Body paragraph text (the base size step).
  body,

  /// Section title / heading (`bodySize * titleScale`, w700, serif-led).
  title,

  /// Emphasised inline run (italic, same size).
  emphasis,

  /// Strong inline run (bold, same size).
  strong,

  /// Image caption / secondary text (`bodySize + captionSizeDelta`, italic).
  caption,

  /// A cite/epigraph quote line — body size, italic (the indent + left rule are
  /// applied by the renderer, not the style).
  quote,

  /// A `<text-author>` attribution — caption-sized italic (the em-dash + right
  /// alignment are applied by the renderer).
  attribution,

  /// A `<subtitle>` sub-heading — slightly larger than body, bold (centred by
  /// the renderer).
  subtitle,

  /// A monospace `<code>` inline run — body size, monospace family.
  code,
}

// ---------------------------------------------------------------------------
// Reading-canvas COLOR tokens
// ---------------------------------------------------------------------------

/// The reading-canvas palette as a [ThemeExtension] (design-spec C.2).
///
/// Carries the six canvas colors for one [ReadingPalette]. The three concrete
/// palettes ([paper], [sepia], [night]) hold the exact hex from the spec table;
/// resolve the active one via [of] (mirrors `AppSemanticColorsX`).
@immutable
class ReadingThemeColors extends ThemeExtension<ReadingThemeColors> {
  const ReadingThemeColors({
    required this.readingBackground,
    required this.readingText,
    required this.readingTextSecondary,
    required this.readingLink,
    required this.readingDivider,
    required this.readingSelection,
  });

  /// Full-bleed canvas background (and system-bar tint while immersive).
  final Color readingBackground;

  /// Primary body-text color (applied by the canvas, not by the style table).
  final Color readingText;

  /// Captions / section sub-labels.
  final Color readingTextSecondary;

  /// Footnote markers / hyperlinks (kept reachable — CEO ruling 4).
  final Color readingLink;

  /// Scene-break / divider hairline.
  final Color readingDivider;

  /// Text-selection highlight.
  final Color readingSelection;

  /// Paper — warm off-white (the default light reading surface).
  static const ReadingThemeColors paper = ReadingThemeColors(
    readingBackground: Color(0xFFFAF8F4),
    readingText: Color(0xFF1A1A1A),
    readingTextSecondary: Color(0xFF5C5C5C),
    readingLink: Color(0xFF4F5BD5),
    readingDivider: Color(0xFFE3DED3),
    readingSelection: Color(0x334F5BD5),
  );

  /// Sepia — warm tinted paper.
  static const ReadingThemeColors sepia = ReadingThemeColors(
    readingBackground: Color(0xFFF4ECD8),
    readingText: Color(0xFF3A2F1B),
    readingTextSecondary: Color(0xFF6B5D45),
    readingLink: Color(0xFF8A5A2B),
    readingDivider: Color(0xFFD8CBA8),
    readingSelection: Color(0x338A5A2B),
  );

  /// Night — true-dark, OLED-friendly; warm off-white text (not pure white) to
  /// reduce halation.
  static const ReadingThemeColors night = ReadingThemeColors(
    readingBackground: Color(0xFF121212),
    readingText: Color(0xFFD9D4CC),
    readingTextSecondary: Color(0xFF8F8A82),
    readingLink: Color(0xFF9FA8FF),
    readingDivider: Color(0xFF2A2A2A),
    readingSelection: Color(0x339FA8FF),
  );

  /// All three palettes keyed by [ReadingPalette] (design-spec C.2).
  static const Map<ReadingPalette, ReadingThemeColors> all = {
    ReadingPalette.paper: paper,
    ReadingPalette.sepia: sepia,
    ReadingPalette.night: night,
  };

  /// The canvas palette for [palette] (the `context`-friendly resolver).
  static ReadingThemeColors of(ReadingPalette palette) => all[palette]!;

  /// Whether this palette is a dark reading surface — drives the system-bar
  /// icon brightness so the immersive view is seamless (design-spec B.6).
  bool get isDark =>
      ThemeData.estimateBrightnessForColor(readingBackground) ==
      Brightness.dark;

  @override
  ReadingThemeColors copyWith({
    Color? readingBackground,
    Color? readingText,
    Color? readingTextSecondary,
    Color? readingLink,
    Color? readingDivider,
    Color? readingSelection,
  }) =>
      ReadingThemeColors(
        readingBackground: readingBackground ?? this.readingBackground,
        readingText: readingText ?? this.readingText,
        readingTextSecondary: readingTextSecondary ?? this.readingTextSecondary,
        readingLink: readingLink ?? this.readingLink,
        readingDivider: readingDivider ?? this.readingDivider,
        readingSelection: readingSelection ?? this.readingSelection,
      );

  @override
  ReadingThemeColors lerp(ThemeExtension<ReadingThemeColors>? other, double t) {
    if (other is! ReadingThemeColors) return this;
    return ReadingThemeColors(
      readingBackground:
          Color.lerp(readingBackground, other.readingBackground, t)!,
      readingText: Color.lerp(readingText, other.readingText, t)!,
      readingTextSecondary:
          Color.lerp(readingTextSecondary, other.readingTextSecondary, t)!,
      readingLink: Color.lerp(readingLink, other.readingLink, t)!,
      readingDivider: Color.lerp(readingDivider, other.readingDivider, t)!,
      readingSelection:
          Color.lerp(readingSelection, other.readingSelection, t)!,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReadingThemeColors &&
      other.readingBackground == readingBackground &&
      other.readingText == readingText &&
      other.readingTextSecondary == readingTextSecondary &&
      other.readingLink == readingLink &&
      other.readingDivider == readingDivider &&
      other.readingSelection == readingSelection;

  @override
  int get hashCode => Object.hash(
        readingBackground,
        readingText,
        readingTextSecondary,
        readingLink,
        readingDivider,
        readingSelection,
      );
}

// ---------------------------------------------------------------------------
// Highlight palette tokens (Epic C / ADR-C2/C4)
// ---------------------------------------------------------------------------

/// The four fixed highlight colors (Epic C / ADR-C4), in `colorId` index order:
/// yellow(0) / green(1) / blue(2) / pink(3). The swatch row, the bookmarks-sheet
/// color dots, the derived "last-used color", AND the colored-background render
/// all key off this index order — do not reorder.
enum HighlightColor {
  /// colorId 0 — the default ("last-used" when none yet).
  yellow,

  /// colorId 1.
  green,

  /// colorId 2.
  blue,

  /// colorId 3.
  pink;

  /// The number of palette colors — the single source of truth for the palette
  /// size in the Flutter layer, derived from [values.length] (add an enum member
  /// and this follows automatically). The Flutter-free domain mirror
  /// `kHighlightColorCount` is locked to this by a cross-assertion test
  /// (TC-C-PAL-001) so the two can never silently diverge.
  static final int count = values.length;
}

/// The single, day/night-aware highlight color source (Epic C / ADR-C2): one
/// place every highlight color comes from (the swatch row, the color dots, the
/// colored-background render — C-S3). Tokens-only — the hex live here in
/// `reading_theme.dart`, never a raw literal at a call site.
///
/// The colors are tuned **per reading surface brightness**: a light surface
/// (paper/sepia) gets soft pastel fills that stay legible behind dark body
/// text; a dark surface (night) gets dimmer, desaturated fills so a highlight
/// reads as a tint behind the warm off-white text (not a glaring block) and
/// keeps the ≥ body-text contrast the reader guarantees.
abstract final class HighlightPalette {
  const HighlightPalette._();

  /// Light-surface (paper/sepia) highlight fills, indexed by [HighlightColor].
  static const Map<HighlightColor, Color> _light = {
    HighlightColor.yellow: Color(0x80FFE27A), // soft amber
    HighlightColor.green: Color(0x8092E6A6), // soft mint
    HighlightColor.blue: Color(0x809AC7FF), // soft sky
    HighlightColor.pink: Color(0x80FFA6C9), // soft rose
  };

  /// Dark-surface (night) highlight fills, indexed by [HighlightColor]. Dimmer +
  /// desaturated so the highlight reads as a tint behind the off-white text.
  static const Map<HighlightColor, Color> _dark = {
    HighlightColor.yellow: Color(0x66B89A33),
    HighlightColor.green: Color(0x663E8C5A),
    HighlightColor.blue: Color(0x664C6FA8),
    HighlightColor.pink: Color(0x66A85577),
  };

  /// The day/night-aware render [Color] for [colorId] on the [palette] surface
  /// (Epic C / ADR-C2). An out-of-range [colorId] **clamps** to the valid range
  /// (`0..3`) — a corrupt / future-build colorId degrades to yellow rather than
  /// crashing the render (TC-C-PAL-003). The single color source — the swatch
  /// row, the dots, AND the highlight background all call this.
  static Color paletteColor(int colorId, ReadingPalette palette) {
    final clamped = colorId.clamp(0, HighlightColor.count - 1);
    final color = HighlightColor.values[clamped];
    final isDark = ReadingThemeColors.of(palette).isDark;
    return (isDark ? _dark : _light)[color]!;
  }
}

// ---------------------------------------------------------------------------
// Reading TYPE-SCALE tokens
// ---------------------------------------------------------------------------

/// One body size step: its [fontSize] and line-[height] multiple (design-spec
/// C.3 body table).
@immutable
class ReadingSizeSpec {
  const ReadingSizeSpec({required this.fontSize, required this.height});

  /// Body font size in logical px.
  final double fontSize;

  /// Line-height as a multiple of [fontSize].
  final double height;
}

/// The constant reading-type tokens (design-spec C.3 / C.4).
///
/// Holds the platform font stacks, the six-step body-size table, and the
/// derivation constants ([titleScale], [captionSizeDelta]) plus [defaultStep].
abstract final class ReadingTokens {
  const ReadingTokens._();

  /// Serif family token. No bundled font ships in MVP — a platform stack is
  /// used via [serifFallback]; the token name stays stable so bundling a face
  /// later is a one-line swap.
  static const String serifFamily = 'Georgia';

  /// Serif fallback stack.
  static const List<String> serifFallback = ['Georgia', 'Noto Serif', 'serif'];

  /// Sans family token.
  static const String sansFamily = 'Inter';

  /// Sans fallback stack.
  static const List<String> sansFallback = ['Inter', 'Roboto', 'sans-serif'];

  /// Monospace family token (inline `<code>` runs — fb2-rich-formatting #8). No
  /// bundled face ships; a platform stack is used via [monoFallback].
  static const String monoFamily = 'RobotoMono';

  /// Monospace fallback stack.
  static const List<String> monoFallback = [
    'RobotoMono',
    'Menlo',
    'Consolas',
    'monospace',
  ];

  /// The six body size steps (logical px + line-height), design-spec C.3.
  static const Map<ReadingFontSizeStep, ReadingSizeSpec> bodySizeSteps = {
    ReadingFontSizeStep.xs: ReadingSizeSpec(fontSize: 15, height: 1.5),
    ReadingFontSizeStep.sm: ReadingSizeSpec(fontSize: 17, height: 1.5),
    ReadingFontSizeStep.md: ReadingSizeSpec(fontSize: 19, height: 1.55),
    ReadingFontSizeStep.lg: ReadingSizeSpec(fontSize: 21, height: 1.55),
    ReadingFontSizeStep.xl: ReadingSizeSpec(fontSize: 24, height: 1.6),
    ReadingFontSizeStep.xxl: ReadingSizeSpec(fontSize: 28, height: 1.6),
  };

  /// Section-title size multiple of the body size (`round(bodySize * 1.5)`).
  static const double titleScale = 1.5;

  /// Title line-height multiple.
  static const double titleHeight = 1.25;

  /// Caption / secondary font-size delta off the body size (design-spec C.3).
  static const double captionSizeDelta = -2;

  // ---- fb2-rich-formatting Round 1 structural tokens (no raw literals) ------

  /// `<subtitle>` sub-heading size multiple of the body size (a touch larger
  /// than body, smaller than a section title).
  static const double subtitleScale = 1.15;

  /// Subtitle line-height multiple.
  static const double subtitleHeight = 1.3;

  /// The smaller font-size **factor** a `<sup>`/`<sub>` run renders at, relative
  /// to its surrounding run (true superscript/subscript size, not a bare style).
  static const double scriptSizeFactor = 0.72;

  /// The baseline shift of a `<sup>`/`<sub>` run as a fraction of the font size
  /// (positive raises for superscript; negated for subscript). Applied in the
  /// renderer via a baseline-shifting span (a bare [TextStyle] cannot raise the
  /// baseline).
  static const double scriptBaselineShiftFactor = 0.33;

  /// The per-side horizontal indent (logical px) of a cite/epigraph quote block
  /// (AC-F2/F4). The left rule sits inside this inset.
  static const double quoteIndent = 24;

  /// The width (logical px) of the per-node left rule on a quote block.
  static const double quoteRuleWidth = 2;

  /// The gap (logical px) between the quote rule and the quote text.
  static const double quoteRuleGap = 12;

  /// The maximum height of a reader image as a **fraction of the viewport
  /// height**, so a large embedded image never dominates a page (AC-F11).
  static const double imageMaxHeightFraction = 0.6;

  /// The font size (logical px) of the centered scene-break ornament (AC-F5).
  static const double sceneBreakOrnamentSize = 20;

  /// The diameter (logical px) of a highlight color swatch in the selection-mode
  /// bar's recolor row + the bookmarks-sheet color dots (Epic C / C-S2/S4).
  static const double highlightSwatchSize = 24;

  /// Per-section-depth heading shrink (logical px deducted from the title size
  /// per level below the top, so Book One > Chapter I reads as a hierarchy —
  /// AC-F6).
  static const double headingLevelShrink = 2;

  /// The maximum total heading shrink (logical px) — deeper levels never drop
  /// the title below a readable size.
  static const double headingShrinkCap = 6;

  // ---- fb2-rich-formatting Round 2 body-typography tokens (no raw literals) -

  /// The body paragraph **first-line indent**, expressed as a multiple of the
  /// active body font size ("em"-relative, design-spec C / AC-F1). em-relative
  /// (not a fixed px) so the indent scales with the chosen size step — a larger
  /// font gets a proportionally larger indent, the book-typography convention.
  /// `1.5` is squarely in the conventional 1.2–1.6 em range (≈ 28.5 px at the
  /// `md` 19 px body). The renderer multiplies this by the resolved body
  /// `fontSize` and renders it as a **leading [WidgetSpan]+[SizedBox]** (the
  /// selection-safe technique — a whitespace span would leak phantom characters
  /// into a copy; the `SizedBox` placeholder carries no selectable text, so the
  /// `SelectionArea` copy is artifact-free — AC-NF3).
  static const double bodyFirstLineIndentEm = 1.5;

  // The tuned body **line-height** (leading) is NOT a separate constant: it is
  // carried per size step on [ReadingSizeSpec.height] (the `bodySizeSteps`
  // table — 1.5 → 1.6, the book-like ~1.45–1.55+ range), and the `body` role
  // applies it directly via the step's `height` (AC-F1). Keeping it on the size
  // step means the leading tapers correctly with the font size and stays a
  // single source of truth — there is no parallel line-height token to drift.

  // ---- reader-display-2 body weight + line-spacing maps (one home) ----------
  //
  // The two user-facing display knobs added in v6→v7 resolve to concrete render
  // values HERE — the single mapping home (no raw FontWeight/height literal at a
  // call site). The body role reads [fontWeightValue] as its BASE weight and
  // [lineHeightFor] as its leading; [strongWeightFor] keeps a `<strong>` run
  // reliably bolder than ANY chosen base.

  /// The concrete [FontWeight] for each [ReadingFontWeight] base step
  /// (light→w300 … semibold→w600). The body prose renders at the chosen one.
  static const Map<ReadingFontWeight, FontWeight> fontWeightValues = {
    ReadingFontWeight.light: FontWeight.w300,
    ReadingFontWeight.regular: FontWeight.w400,
    ReadingFontWeight.medium: FontWeight.w500,
    ReadingFontWeight.semibold: FontWeight.w600,
  };

  /// The default body weight (`regular` = `w400` — the prior hard-coded body
  /// weight, so an un-set book reads byte-identically to pre-v7).
  static const ReadingFontWeight defaultFontWeight = ReadingFontWeight.regular;

  /// The resolved [FontWeight] for [weight] (the body BASE weight).
  static FontWeight fontWeightValue(ReadingFontWeight weight) =>
      fontWeightValues[weight]!;

  /// The line-height (leading) multiplier for each [ReadingLineSpacing] step. The
  /// steps are tuned to be clearly distinct; `normal` (`1.45`) ≈ the prior
  /// per-step body leading, so an un-set book is visually unchanged.
  static const Map<ReadingLineSpacing, double> lineSpacingHeights = {
    // `compact` (1.05) is the new tightest step — as tight as other reading
    // apps, below the former `tight` floor. A multiplier ≥ 1.0 keeps adjacent
    // Cyrillic ascenders/descenders from colliding (Flutter overflows the line
    // box rather than clipping, but ≥ 1.05 stays clean on the serif faces).
    ReadingLineSpacing.compact: 1.05,
    ReadingLineSpacing.tight: 1.25,
    ReadingLineSpacing.normal: 1.45,
    ReadingLineSpacing.relaxed: 1.7,
    ReadingLineSpacing.loose: 1.95,
  };

  /// The default line spacing (`normal` = `1.45×`).
  static const ReadingLineSpacing defaultLineSpacing =
      ReadingLineSpacing.normal;

  /// The resolved body line-height multiplier for [spacing].
  static double lineHeightFor(ReadingLineSpacing spacing) =>
      lineSpacingHeights[spacing]!;

  /// The ordered line-spacing steps (tightest → loosest) — drives the settings
  /// panel's −/+ stepper (the 5 steps overflow a single `SegmentedButton`, so the
  /// control mirrors the font-size stepper instead).
  static const List<ReadingLineSpacing> orderedLineSpacings = [
    ReadingLineSpacing.compact,
    ReadingLineSpacing.tight,
    ReadingLineSpacing.normal,
    ReadingLineSpacing.relaxed,
    ReadingLineSpacing.loose,
  ];

  /// The step one notch looser than [spacing], or [spacing] itself at the max
  /// (`loose`).
  static ReadingLineSpacing lineSpacingUp(ReadingLineSpacing spacing) {
    final i = orderedLineSpacings.indexOf(spacing);
    return i < orderedLineSpacings.length - 1
        ? orderedLineSpacings[i + 1]
        : spacing;
  }

  /// The step one notch tighter than [spacing], or [spacing] itself at the min
  /// (`compact`).
  static ReadingLineSpacing lineSpacingDown(ReadingLineSpacing spacing) {
    final i = orderedLineSpacings.indexOf(spacing);
    return i > 0 ? orderedLineSpacings[i - 1] : spacing;
  }

  /// Whether [spacing] is the loosest step (the `+` action disables).
  static bool isMaxLineSpacing(ReadingLineSpacing spacing) =>
      spacing == ReadingLineSpacing.loose;

  /// Whether [spacing] is the tightest step (the `−` action disables).
  static bool isMinLineSpacing(ReadingLineSpacing spacing) =>
      spacing == ReadingLineSpacing.compact;

  /// The number of [FontWeight.values] steps a `<strong>` run is bumped above the
  /// body base (so strong stays visibly heavier than the chosen base).
  static const int strongWeightBump = 3;

  /// The minimum weight a `<strong>` run ever renders at — so strong is bold even
  /// under a `light` base (the prior fixed strong weight).
  static const FontWeight strongWeightFloor = FontWeight.w700;

  /// The `<strong>` run weight for a body [base] weight: at least
  /// [strongWeightFloor] (so strong is never non-bold), and at least
  /// [strongWeightBump] [FontWeight] steps heavier than the base (so a heavier
  /// base still gets a heavier strong), capped at `w900`. light(w300)→w700,
  /// regular(w400)→w700, medium(w500)→w800, semibold(w600)→w900.
  static FontWeight strongWeightFor(ReadingFontWeight base) {
    final baseWeight = fontWeightValue(base);
    final baseIndex = FontWeight.values.indexOf(baseWeight);
    final bumped =
        (baseIndex + strongWeightBump).clamp(0, FontWeight.values.length - 1);
    final floorIndex = FontWeight.values.indexOf(strongWeightFloor);
    return FontWeight.values[bumped > floorIndex ? bumped : floorIndex];
  }

  /// The default body step (`md`).
  static const ReadingFontSizeStep defaultStep = ReadingFontSizeStep.md;

  /// The ordered step list (small → large) for stepping the size up/down.
  static const List<ReadingFontSizeStep> orderedSteps = [
    ReadingFontSizeStep.xs,
    ReadingFontSizeStep.sm,
    ReadingFontSizeStep.md,
    ReadingFontSizeStep.lg,
    ReadingFontSizeStep.xl,
    ReadingFontSizeStep.xxl,
  ];

  /// The step one notch larger than [step], or [step] itself at the max (`xxl`).
  static ReadingFontSizeStep stepUp(ReadingFontSizeStep step) {
    final i = orderedSteps.indexOf(step);
    return i < orderedSteps.length - 1 ? orderedSteps[i + 1] : step;
  }

  /// The step one notch smaller than [step], or [step] itself at the min (`xs`).
  static ReadingFontSizeStep stepDown(ReadingFontSizeStep step) {
    final i = orderedSteps.indexOf(step);
    return i > 0 ? orderedSteps[i - 1] : step;
  }

  /// Whether [step] is the largest available step (the `A+` action disables).
  static bool isMaxStep(ReadingFontSizeStep step) =>
      step == ReadingFontSizeStep.xxl;

  /// Whether [step] is the smallest available step (the `A−` action disables).
  static bool isMinStep(ReadingFontSizeStep step) =>
      step == ReadingFontSizeStep.xs;
}

/// Resolves a composed reading [TextStyle] for a `(family, step, role)` tuple
/// (design-spec C.3).
///
/// Color is intentionally **omitted** — the canvas applies
/// [ReadingThemeColors.readingText] / `readingTextSecondary` per role, so the
/// style table is brightness-agnostic (same discipline as `AppTypography`).
abstract final class ReadingTextStyles {
  const ReadingTextStyles._();

  /// The composed [TextStyle] for [family] at [step] for [role].
  ///
  /// Titles use the **serif** face for a "book" feel unless the user picked
  /// Sans, in which case titles follow Sans (respect the choice — design-spec
  /// C.3). Caption size is `bodySize + captionSizeDelta`.
  ///
  /// [fontWeight] + [lineSpacing] are the reader-display-2 BODY knobs (v6→v7):
  ///  * the **prose body roles** (body/emphasis/caption/quote/attribution/code)
  ///    render at the resolved base [FontWeight] ([ReadingTokens.fontWeightValue])
  ///    and the resolved line-height ([ReadingTokens.lineHeightFor]) — overriding
  ///    the per-step leading so the user's "space between lines" choice applies;
  ///  * **strong** stays reliably bolder than the base via
  ///    [ReadingTokens.strongWeightFor] (so a `light` base never makes `<strong>`
  ///    look non-bold), at the same body line-height;
  ///  * **headings/subtitle** keep their OWN structural weight (`w700+`) and
  ///    leading (`titleHeight`/`subtitleHeight`) — the body knobs do not flatten a
  ///    heading. They default ([defaultFontWeight]/[defaultLineSpacing]) so the
  ///    many call sites that omit them render byte-identically to pre-v7.
  static TextStyle resolve({
    required ReadingFontFamily family,
    required ReadingFontSizeStep step,
    required ReadingTextRole role,
    ReadingFontWeight fontWeight = ReadingTokens.defaultFontWeight,
    ReadingLineSpacing lineSpacing = ReadingTokens.defaultLineSpacing,
  }) {
    final body = ReadingTokens.bodySizeSteps[step]!;
    // The body knobs: the chosen base weight + the chosen line-height (leading),
    // overriding the per-step `body.height` so the user's spacing choice wins.
    final baseWeight = ReadingTokens.fontWeightValue(fontWeight);
    final bodyHeight = ReadingTokens.lineHeightFor(lineSpacing);

    switch (role) {
      case ReadingTextRole.body:
        return _styled(family, body.fontSize, bodyHeight)
            .copyWith(fontWeight: baseWeight);
      case ReadingTextRole.emphasis:
        return _styled(family, body.fontSize, bodyHeight)
            .copyWith(fontWeight: baseWeight, fontStyle: FontStyle.italic);
      case ReadingTextRole.strong:
        // Strong stays clearly bolder than the base under ANY base (≥ w700).
        return _styled(family, body.fontSize, bodyHeight).copyWith(
          fontWeight: ReadingTokens.strongWeightFor(fontWeight),
        );
      case ReadingTextRole.caption:
        return _styled(
          family,
          body.fontSize + ReadingTokens.captionSizeDelta,
          bodyHeight,
        ).copyWith(fontWeight: baseWeight, fontStyle: FontStyle.italic);
      case ReadingTextRole.quote:
        // A cite/epigraph quote line: body size, italic (indent + rule are the
        // renderer's; the style only carries the italic + face).
        return _styled(family, body.fontSize, bodyHeight)
            .copyWith(fontWeight: baseWeight, fontStyle: FontStyle.italic);
      case ReadingTextRole.attribution:
        // A <text-author> line: caption-sized italic (the em-dash + right align
        // are the renderer's job).
        return _styled(
          family,
          body.fontSize + ReadingTokens.captionSizeDelta,
          bodyHeight,
        ).copyWith(fontWeight: baseWeight, fontStyle: FontStyle.italic);
      case ReadingTextRole.subtitle:
        // A <subtitle> sub-heading: a touch larger than body, bold; led by the
        // body family (a subtitle is not a section title). Centred by renderer.
        // Structural — keeps its own w700 + subtitleHeight (NOT the body knobs).
        final subtitleSize =
            (body.fontSize * ReadingTokens.subtitleScale).roundToDouble();
        return _styled(family, subtitleSize, ReadingTokens.subtitleHeight)
            .copyWith(fontWeight: FontWeight.w700);
      case ReadingTextRole.code:
        // Inline <code>: body size, monospace family (body line-height applies).
        return _styledMono(family, body.fontSize, bodyHeight);
      case ReadingTextRole.title:
        // Titles lead with serif unless the user chose Sans. Structural — keeps
        // its own w700 + titleHeight (independent of the body weight/spacing).
        final titleFamily =
            family == ReadingFontFamily.sans ? family : ReadingFontFamily.serif;
        final titleSize =
            (body.fontSize * ReadingTokens.titleScale).roundToDouble();
        return _styled(titleFamily, titleSize, ReadingTokens.titleHeight)
            .copyWith(fontWeight: FontWeight.w700);
    }
  }

  /// A monospace style at [size]/[height] (for inline `<code>` runs), wiring the
  /// platform monospace stack via [ReadingTokens.monoFallback].
  static TextStyle _styledMono(
    ReadingFontFamily family,
    double size,
    double height,
  ) =>
      TextStyle(
        fontFamily: ReadingTokens.monoFamily,
        fontFamilyFallback: ReadingTokens.monoFallback,
        fontSize: size,
        height: height,
      );

  /// Builds the base style for [family] at [size]/[height], wiring the platform
  /// font + its fallback stack.
  static TextStyle _styled(
    ReadingFontFamily family,
    double size,
    double height,
  ) {
    final isSerif = family == ReadingFontFamily.serif;
    return TextStyle(
      fontFamily:
          isSerif ? ReadingTokens.serifFamily : ReadingTokens.sansFamily,
      fontFamilyFallback:
          isSerif ? ReadingTokens.serifFallback : ReadingTokens.sansFallback,
      fontSize: size,
      height: height,
    );
  }
}
