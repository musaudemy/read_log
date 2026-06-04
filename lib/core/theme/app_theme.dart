import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_spacing.dart';

/// Builds ReadLog's light and dark [ThemeData].
///
/// Both themes are Material 3 ([ThemeData.useMaterial3] = true) and derive
/// their full palette from the single [AppColors.seed] via
/// [ColorScheme.fromSeed] — giving the app its cohesive, minimal look with
/// system light/dark support (AC-NF1). Shared component tweaks (rounded cards,
/// restrained elevation, one divider weight) are factored into [_base] so the
/// two themes can never drift apart.
abstract final class AppTheme {
  const AppTheme._();

  /// The light theme.
  static ThemeData get light => _base(
        ColorScheme.fromSeed(
          seedColor: AppColors.seed,
        ),
        AppColors.lightSemantics,
      );

  /// The dark theme.
  static ThemeData get dark => _base(
        ColorScheme.fromSeed(
          seedColor: AppColors.seed,
          brightness: Brightness.dark,
        ),
        AppColors.darkSemantics,
      );

  /// Applies the shared, brightness-agnostic component styling on top of a
  /// generated [scheme], and registers the [semantics] extension.
  static ThemeData _base(ColorScheme scheme, AppSemanticColors semantics) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      extensions: <ThemeExtension<dynamic>>[semantics],
    );

    return base.copyWith(
      // Flat, content-first surfaces — no heavy shadows.
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      // Rounded 16dp cards with hairline outline instead of elevation.
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: scheme.surfaceTint,
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardRadius,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      // One divider weight, used everywhere.
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 1,
        color: scheme.outlineVariant,
      ),
      // Filled, slightly-rounded inputs (used by AppTextField).
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        border: OutlineInputBorder(
          borderRadius:
              const BorderRadius.all(Radius.circular(AppRadius.small)),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius:
              const BorderRadius.all(Radius.circular(AppRadius.small)),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius:
              const BorderRadius.all(Radius.circular(AppRadius.small)),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
      ),
      // Comfortable, ≥ 48dp touch targets for the primary action.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.small)),
          ),
        ),
      ),
      // Ensure tappable affordances meet the 48dp minimum (AC-NF1 a11y).
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}
