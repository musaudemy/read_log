import 'package:flutter/material.dart';

/// Typography tokens for ReadLog.
///
/// ReadLog leans on Material 3's default type scale for body and UI text
/// (clean, system-native, no bundled font). On top of that it defines **two
/// app-specific roles** for the headline reading metric:
///
///  * [statHeadline] — the big, confident "today's total" number shown in the
///    home app bar and the stats summary (AC-08 / SP-02 AC-4). It is sized for
///    prominence but stays single-purpose so features never restyle it.
///  * [statLabel] — the small, muted caption beneath a stat ("pages today").
///
/// Colors are intentionally **omitted** here — text styles inherit the right
/// on-surface color from the active [ColorScheme], keeping contrast correct in
/// both themes (SP-02 AC-3).
abstract final class AppTypography {
  const AppTypography._();

  /// Letter-spacing pulled tight for large numerals so the headline reads as
  /// one confident figure rather than spaced digits.
  static const double _headlineTracking = -1.0;

  /// The large reading-total number (e.g. the app-bar "today" figure).
  ///
  /// Built from M3's `displaySmall` so it scales with the platform type ramp,
  /// then made bold and tightly tracked. Height is kept compact so a single
  /// line dominates without wasted vertical space.
  static TextStyle statHeadline(TextTheme textTheme) {
    final base = textTheme.displaySmall ?? const TextStyle(fontSize: 36);
    return base.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: _headlineTracking,
      height: 1.05,
    );
  }

  /// The small caption that labels a stat value (e.g. "pages today").
  ///
  /// Built from M3's `labelMedium`; callers pair it with a muted color
  /// (`ColorScheme.onSurfaceVariant`) so it recedes behind the headline.
  static TextStyle statLabel(TextTheme textTheme) {
    final base = textTheme.labelMedium ?? const TextStyle(fontSize: 12);
    return base.copyWith(
      fontWeight: FontWeight.w500,
      letterSpacing: 0.3,
    );
  }
}

/// Ergonomic access to the app-specific text styles from a [BuildContext].
///
/// Lets atoms write `context.statHeadline` instead of threading the
/// [TextTheme] manually, while still resolving against the active theme.
extension AppTypographyX on BuildContext {
  /// The big today-total number style for the active theme.
  TextStyle get statHeadline =>
      AppTypography.statHeadline(Theme.of(this).textTheme);

  /// The muted stat caption style for the active theme.
  TextStyle get statLabel => AppTypography.statLabel(Theme.of(this).textTheme);
}
