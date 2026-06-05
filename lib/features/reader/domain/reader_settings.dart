import 'package:equatable/equatable.dart';

import '../../../core/theme/reading_theme.dart';

/// The reader's display/behaviour settings in **design-spec terms** — the
/// reading palette, font family, font-size step and orientation lock the reader
/// UI actually manipulates (design-spec B.3/B.4 + Part C).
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
    required this.orientationLock,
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

  /// Whether the screen orientation is locked to the orientation in effect when
  /// the lock was turned on (design-spec B.3 #6 / B.4).
  final bool orientationLock;

  /// The hardcoded defaults — `paper`, serif, `md`, unlocked (design-spec C
  /// defaults; mirrors `ReaderSettingsDefaults` at the storage layer).
  static const ReaderSettings defaults = ReaderSettings(
    palette: ReadingPalette.paper,
    dayPalette: ReadingPalette.paper,
    fontFamily: ReadingFontFamily.serif,
    fontSizeStep: ReadingTokens.defaultStep,
    orientationLock: false,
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

  /// The settings after flipping serif↔sans.
  ReaderSettings toggleFamily() => copyWith(
        fontFamily: fontFamily == ReadingFontFamily.serif
            ? ReadingFontFamily.sans
            : ReadingFontFamily.serif,
      );

  /// The settings after flipping the orientation lock.
  ReaderSettings toggleOrientationLock() =>
      copyWith(orientationLock: !orientationLock);

  ReaderSettings copyWith({
    ReadingPalette? palette,
    ReadingPalette? dayPalette,
    ReadingFontFamily? fontFamily,
    ReadingFontSizeStep? fontSizeStep,
    bool? orientationLock,
  }) =>
      ReaderSettings(
        palette: palette ?? this.palette,
        dayPalette: dayPalette ?? this.dayPalette,
        fontFamily: fontFamily ?? this.fontFamily,
        fontSizeStep: fontSizeStep ?? this.fontSizeStep,
        orientationLock: orientationLock ?? this.orientationLock,
      );

  @override
  List<Object?> get props =>
      [palette, dayPalette, fontFamily, fontSizeStep, orientationLock];
}
