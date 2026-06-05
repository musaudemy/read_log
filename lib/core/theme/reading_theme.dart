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

/// The role a resolved reading [TextStyle] plays in the canvas (design-spec
/// C.3). Each role derives its size/weight/style from the active body step.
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
  static TextStyle resolve({
    required ReadingFontFamily family,
    required ReadingFontSizeStep step,
    required ReadingTextRole role,
  }) {
    final body = ReadingTokens.bodySizeSteps[step]!;

    switch (role) {
      case ReadingTextRole.body:
        return _styled(family, body.fontSize, body.height);
      case ReadingTextRole.emphasis:
        return _styled(family, body.fontSize, body.height)
            .copyWith(fontStyle: FontStyle.italic);
      case ReadingTextRole.strong:
        return _styled(family, body.fontSize, body.height)
            .copyWith(fontWeight: FontWeight.w700);
      case ReadingTextRole.caption:
        return _styled(
          family,
          body.fontSize + ReadingTokens.captionSizeDelta,
          body.height,
        ).copyWith(fontStyle: FontStyle.italic);
      case ReadingTextRole.title:
        // Titles lead with serif unless the user chose Sans.
        final titleFamily =
            family == ReadingFontFamily.sans ? family : ReadingFontFamily.serif;
        final titleSize =
            (body.fontSize * ReadingTokens.titleScale).roundToDouble();
        return _styled(titleFamily, titleSize, ReadingTokens.titleHeight)
            .copyWith(fontWeight: FontWeight.w700);
    }
  }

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
