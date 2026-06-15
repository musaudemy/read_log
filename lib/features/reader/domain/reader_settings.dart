import 'package:equatable/equatable.dart';

import '../../../core/theme/reading_theme.dart';

/// The reader's in-app screen-orientation override (reader-fixes Task 7 / bug
/// #7). A **3-state** choice that the reader *forces* via
/// `SystemChrome.setPreferredOrientations` regardless of the OS auto-rotate
/// setting (AC-7A/7B) — it **replaces** the old `bool orientationLock`
/// "lock to current" (which had no path to landscape when system auto-rotate was
/// off). A framework-free domain enum (no Flutter import).
enum ReaderOrientation {
  /// Follow the device (all four `DeviceOrientation`s allowed).
  auto,

  /// Force portrait (`portraitUp` / `portraitDown`), overriding auto-rotate.
  portrait,

  /// Force landscape (`landscapeLeft` / `landscapeRight`), overriding
  /// auto-rotate — the path the old bool lock could never reach.
  landscape,
}

/// The reader's user-controlled side **reading margin** (reader-polish-2 Task B
/// / AC-P3). Maps to the reader body's **horizontal** padding; the **default is
/// [none]** = no left/right gutter (edge-to-edge text — the explicit owner ask,
/// AC-P4). Persisted per-book + global default like the other reader settings
/// (an additive v3→v4 `ReaderSettings.readingMargin` column). A framework-free
/// domain enum (no Flutter import); the actual gutter is now a **fraction of the
/// available width** (none→0.0, small→0.04, medium→0.10, large→0.18 — see
/// `readingMarginFraction` in the reader page, reader-polish-6) multiplied by the
/// laid-out width, so the steps scale with the screen instead of a fixed token.
enum ReadingMargin {
  /// No side margin — 0 horizontal padding (the AC-P4 default; edge-to-edge).
  none,

  /// A small side margin.
  small,

  /// A medium side margin.
  medium,

  /// A large side margin.
  large,
}

/// The reader's display/behaviour settings in **design-spec terms** — the
/// reading palette, font family, font-size step and forced orientation the
/// reader UI actually manipulates (design-spec B.3/B.4 + Part C; reader-fixes
/// Task 7).
///
/// This is the presentation-facing shape. It is **decoded from / encoded to**
/// the frozen sp-r1 `ReaderSettings` storage (a `fontScale` double, a
/// `fontFamily`/`themeMode`/`orientationLock` token triple) by
/// [ReaderSettingsCodec] — sp-r6 changes **no** schema (the v3 columns were
/// frozen by sp-r1 / C5; this step is additive). The codec keeps the lossy
/// detail in one place: the size step round-trips through the stored
/// `fontScale`, and the "remembered day palette" for the day↔night quick toggle
/// (design-spec C.2) is folded into the single `themeMode` token so no new
/// column is needed.
class ReaderSettings extends Equatable {
  const ReaderSettings({
    required this.palette,
    required this.dayPalette,
    required this.fontFamily,
    required this.fontSizeStep,
    required this.orientation,
    this.readingMargin = ReadingMargin.none,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
  });

  /// The currently active reading palette (paper / sepia / night).
  final ReadingPalette palette;

  /// The light palette to return to when toggling **off** night (the
  /// "remembered day palette", design-spec C.2). Always a light palette
  /// (paper or sepia); never `night`.
  final ReadingPalette dayPalette;

  /// The active reading font family (serif / sans).
  final ReadingFontFamily fontFamily;

  /// The active body font-size step (xs … xxl).
  final ReadingFontSizeStep fontSizeStep;

  /// The forced screen orientation (auto / portrait / landscape) — the reader
  /// applies it via `SystemChrome.setPreferredOrientations`, overriding the OS
  /// auto-rotate setting (reader-fixes Task 7 / AC-7A).
  final ReaderOrientation orientation;

  /// The user-controlled side reading margin (reader-polish-2 Task B / AC-P3),
  /// driving the reader body's horizontal padding. Defaults [ReadingMargin.none]
  /// = no side gutter (AC-P4).
  final ReadingMargin readingMargin;

  /// The user-controlled body **font weight** (reader-display-2): the base weight
  /// the body prose renders at, resolved to a [FontWeight] via
  /// [ReadingTokens.fontWeightValue]. Defaults [ReadingFontWeight.regular].
  final ReadingFontWeight fontWeight;

  /// The user-controlled **line spacing** (reader-display-2): the body prose
  /// line-height, resolved to a multiplier via [ReadingTokens.lineHeightFor].
  /// Defaults [ReadingLineSpacing.normal].
  final ReadingLineSpacing lineSpacing;

  /// The hardcoded defaults — `paper`, serif, `md`, `auto` orientation,
  /// **`none` margin**, **`regular` weight**, **`normal` line spacing**
  /// (design-spec C defaults + AC-P4 + reader-display-2; mirrors
  /// `ReaderSettingsDefaults` at the storage layer).
  static const ReaderSettings defaults = ReaderSettings(
    palette: ReadingPalette.paper,
    dayPalette: ReadingPalette.paper,
    fontFamily: ReadingFontFamily.serif,
    fontSizeStep: ReadingTokens.defaultStep,
    orientation: ReaderOrientation.auto,
    readingMargin: ReadingMargin.none,
    fontWeight: ReadingTokens.defaultFontWeight,
    lineSpacing: ReadingTokens.defaultLineSpacing,
  );

  /// Whether the active palette is `night` (drives the day/night quick toggle
  /// icon — it shows the *target* state).
  bool get isNight => palette == ReadingPalette.night;

  /// The settings after flipping the day↔night quick toggle (design-spec B.3
  /// #1): night → the remembered [dayPalette]; any light palette → night
  /// (remembering the light one as [dayPalette]).
  ReaderSettings toggleDayNight() => isNight
      ? copyWith(palette: dayPalette)
      : copyWith(palette: ReadingPalette.night, dayPalette: palette);

  /// The settings after choosing [next] from the full 3-way picker. Choosing a
  /// light palette updates the remembered [dayPalette] too.
  ReaderSettings withPalette(ReadingPalette next) =>
      next == ReadingPalette.night
          ? copyWith(palette: next)
          : copyWith(palette: next, dayPalette: next);

  /// The settings after stepping the font size up one notch (capped at `xxl`).
  ReaderSettings stepFontUp() =>
      copyWith(fontSizeStep: ReadingTokens.stepUp(fontSizeStep));

  /// The settings after stepping the font size down one notch (floored at `xs`).
  ReaderSettings stepFontDown() =>
      copyWith(fontSizeStep: ReadingTokens.stepDown(fontSizeStep));

  /// The settings after choosing an explicit [next] orientation (the settings
  /// sheet's 3-way segmented control — design-spec B.4 / AC-7A).
  ReaderSettings withOrientation(ReaderOrientation next) =>
      copyWith(orientation: next);

  /// The settings after choosing an explicit [next] reading margin (the settings
  /// sheet's 4-way segmented control — reader-polish-2 AC-P3).
  ReaderSettings withMargin(ReadingMargin next) =>
      copyWith(readingMargin: next);

  /// The settings after choosing an explicit [next] body font weight (the
  /// settings panel's 4-way segmented control — reader-display-2).
  ReaderSettings withFontWeight(ReadingFontWeight next) =>
      copyWith(fontWeight: next);

  /// The settings after choosing an explicit [next] line spacing (the settings
  /// panel's 4-way segmented control — reader-display-2).
  ReaderSettings withLineSpacing(ReadingLineSpacing next) =>
      copyWith(lineSpacing: next);

  ReaderSettings copyWith({
    ReadingPalette? palette,
    ReadingPalette? dayPalette,
    ReadingFontFamily? fontFamily,
    ReadingFontSizeStep? fontSizeStep,
    ReaderOrientation? orientation,
    ReadingMargin? readingMargin,
    ReadingFontWeight? fontWeight,
    ReadingLineSpacing? lineSpacing,
  }) =>
      ReaderSettings(
        palette: palette ?? this.palette,
        dayPalette: dayPalette ?? this.dayPalette,
        fontFamily: fontFamily ?? this.fontFamily,
        fontSizeStep: fontSizeStep ?? this.fontSizeStep,
        orientation: orientation ?? this.orientation,
        readingMargin: readingMargin ?? this.readingMargin,
        fontWeight: fontWeight ?? this.fontWeight,
        lineSpacing: lineSpacing ?? this.lineSpacing,
      );

  @override
  List<Object?> get props => [
        palette,
        dayPalette,
        fontFamily,
        fontSizeStep,
        orientation,
        readingMargin,
        fontWeight,
        lineSpacing,
      ];
}
