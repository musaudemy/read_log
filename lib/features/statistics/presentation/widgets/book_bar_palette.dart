import 'package:flutter/material.dart';

/// A fixed categorical palette for the Week view's per-book stacked bars. Each
/// book is assigned a **stable index** (its rank in the window's per-book
/// breakdown) and paints in [color]`(index)`; the palette wraps past its length
/// so an unusually large library still renders. The hues are spread and
/// mid-saturated so adjacent books stay distinguishable on both the light and
/// dark surfaces. The single source of book-bar colors (tokens-only — no raw
/// color literal at a call site), mirroring `HighlightPalette`.
abstract final class BookBarPalette {
  const BookBarPalette._();

  /// The ordered categorical hues, index 0 first (index 0 leads with the app
  /// seed indigo so the most-read book matches the app accent).
  static const List<Color> colors = [
    Color(0xFF4F5BD5), // indigo (app seed)
    Color(0xFF2E9E83), // teal
    Color(0xFFE0823D), // orange
    Color(0xFFC0497B), // magenta
    Color(0xFF6C8BD5), // soft blue
    Color(0xFF7E57C2), // violet
    Color(0xFF8FA135), // olive
    Color(0xFFD64C4C), // red
  ];

  /// The number of distinct colors before the palette wraps.
  static int get length => colors.length;

  /// The bar color for a book at stable [index] (wraps past [length]).
  static Color color(int index) => colors[index % colors.length];
}
