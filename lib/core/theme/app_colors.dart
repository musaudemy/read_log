import 'package:flutter/material.dart';

/// Color tokens for ReadLog.
///
/// The app is built around **one calm indigo seed** ([seed]); Material 3's
/// [ColorScheme.fromSeed] derives the full light/dark palettes from it so the
/// look stays cohesive and minimal (SP-02 design direction / AC-NF1).
///
/// Roles that Material 3 does not model directly — a positive "finished /
/// success" accent and a deliberately *muted* foreground for secondary text —
/// live in [AppSemanticColors], a [ThemeExtension] resolved per brightness so
/// contrast is correct in both themes. Atoms read these via
/// `Theme.of(context).extension<AppSemanticColors>()` and never hard-code a
/// hex value (SP-02 AC-3).
abstract final class AppColors {
  const AppColors._();

  /// The single brand seed: a calm, slightly desaturated indigo.
  static const Color seed = Color(0xFF4F5BD5);

  // --- "Finished / success" accent (book completed, positive deltas) -------
  // Chosen for ≥ 4.5:1 contrast of the matching on-color against the
  // container, in both themes.

  /// Success accent for the light theme (muted green).
  static const Color _successLight = Color(0xFF2E7D52);

  /// Container behind success content on light surfaces.
  static const Color _successContainerLight = Color(0xFFD3EFDD);

  /// Foreground for content on [_successContainerLight].
  static const Color _onSuccessContainerLight = Color(0xFF0B3D26);

  /// Success accent for the dark theme (lighter so it reads on dark).
  static const Color _successDark = Color(0xFF7FD6A4);

  /// Container behind success content on dark surfaces.
  static const Color _successContainerDark = Color(0xFF20503A);

  /// Foreground for content on [_successContainerDark].
  static const Color _onSuccessContainerDark = Color(0xFFCDEFDB);

  /// Semantic colors for the light theme.
  static const AppSemanticColors lightSemantics = AppSemanticColors(
    success: _successLight,
    onSuccess: Colors.white,
    successContainer: _successContainerLight,
    onSuccessContainer: _onSuccessContainerLight,
  );

  /// Semantic colors for the dark theme.
  static const AppSemanticColors darkSemantics = AppSemanticColors(
    success: _successDark,
    onSuccess: Color(0xFF06281A),
    successContainer: _successContainerDark,
    onSuccessContainer: _onSuccessContainerDark,
  );
}

/// App-specific semantic colors not covered by Material 3's [ColorScheme].
///
/// Registered on [ThemeData.extensions] for both themes (see `AppTheme`) so
/// widgets resolve the right shade for the active brightness. The "muted /
/// secondary" foreground intentionally reuses `ColorScheme.onSurfaceVariant`
/// at call-sites (already brightness-correct), so only the success family is
/// modelled here.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
  });

  /// Accent for finished books and positive "▲ N today" feedback.
  final Color success;

  /// Foreground drawn on top of [success].
  final Color onSuccess;

  /// Tonal container behind success content (e.g. a "finished" badge).
  final Color successContainer;

  /// Foreground drawn on top of [successContainer].
  final Color onSuccessContainer;

  @override
  AppSemanticColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
  }) {
    return AppSemanticColors(
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
    );
  }
}

/// Ergonomic access to [AppSemanticColors] from a [BuildContext].
extension AppSemanticColorsX on BuildContext {
  /// The active theme's semantic colors.
  ///
  /// Falls back to the light set if the extension is somehow absent, so atoms
  /// never crash on a bare `ThemeData()` in a test harness.
  AppSemanticColors get semanticColors =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppColors.lightSemantics;
}
