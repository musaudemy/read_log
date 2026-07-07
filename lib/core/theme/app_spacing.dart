import 'package:flutter/widgets.dart';

/// Spacing and shape tokens for ReadLog.
///
/// The single source of truth for every gap, pad, and corner radius in the
/// app. Features and atoms reference these constants instead of raw numbers so
/// the clean, generously-spaced look stays consistent (AC-NF1 / SP-02 AC-3).
///
/// The scale is the conventional 4-based step (`4 · 8 · 12 · 16 · 24 · 32`),
/// named by size so call-sites read as intent (`AppSpacing.lg`) rather than a
/// magic number.
abstract final class AppSpacing {
  const AppSpacing._();

  /// 2dp — micro gap (e.g. inside a dense calendar cell).
  static const double xxs = 2;

  /// 4dp — hairline gap (e.g. between a value and its unit).
  static const double xs = 4;

  /// 8dp — tight gap (icon ↔ label, chip padding).
  static const double sm = 8;

  /// 12dp — compact gap (list-row internal spacing).
  static const double md = 12;

  /// 16dp — the default content padding and gutter.
  static const double lg = 16;

  /// 24dp — section spacing / card inset.
  static const double xl = 24;

  /// 32dp — large breathing room between major blocks.
  static const double xxl = 32;
}

/// Corner-radius tokens.
///
/// ReadLog uses soft, rounded surfaces. Cards and dialogs use [card] (16dp);
/// small pills (chips, progress bars) use [pill] (fully rounded).
abstract final class AppRadius {
  const AppRadius._();

  /// 8dp — small controls (text fields, buttons inherit M3 defaults).
  static const double small = 8;

  /// 12dp — medium surfaces.
  static const double medium = 12;

  /// 16dp — the standard card / dialog radius (SP-02 design direction).
  static const double card = 16;

  /// Fully rounded — chips and the thin progress bar.
  static const double pill = 999;

  /// Convenience [BorderRadius] for the standard card radius.
  static const BorderRadius cardRadius =
      BorderRadius.all(Radius.circular(card));
}
