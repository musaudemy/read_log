import 'package:equatable/equatable.dart';

import 'reader_action.dart';

/// The **persisted, global** reading-controls configuration (Epic A / ADR-A2) —
/// the single source of truth for the two configurable input surfaces plus the
/// brightness dimmer. There is **no** per-book override this round (owner: global
/// only) and **no** transient runtime state (autoscroll is dropped).
///
/// A framework-free [Equatable] value object (no Flutter/Drift import). It is
/// persisted through the `ReaderControls` single-row table via
/// `ReaderControlsCodec`; the cubit/page read it as a plain immutable model.
///
/// The two tap maps are **row-major** lists of length `tapGridColumns *
/// tapGridRows` — `tapSingleActions[i]` / `tapDoubleActions[i]` are the single-
/// and double-tap actions for cell `i` (the same index `cellForLocal` returns).
class ReaderControlsConfig extends Equatable {
  /// Builds a config, **clamping [brightness]** into `[brightnessMin,
  /// brightnessMax]` so the 0.15 floor (and 1.0 ceiling) lives in exactly one
  /// place (the value object — AC-A4). The two action lists must each already be
  /// length `tapGridColumns * tapGridRows` (the codec/[defaults] guarantee this).
  ReaderControlsConfig({
    required this.volumeKeysEnabled,
    required this.volumeUpAction,
    required this.volumeDownAction,
    required this.tapGridColumns,
    required this.tapGridRows,
    required this.tapSingleActions,
    required this.tapDoubleActions,
    required double brightness,
  }) : brightness = _clampBrightness(brightness);

  /// The default grid width (10 columns — AC-A2a).
  static const int defaultColumns = 10;

  /// The default grid height (9 rows — AC-A2a).
  static const int defaultRows = 9;

  /// The brightness floor (max dim; never fully black so controls/badge stay
  /// legible above the scrim — AC-A4 / R-A3).
  static const double brightnessMin = 0.15;

  /// The brightness ceiling (no dim — the scrim is fully transparent).
  static const double brightnessMax = 1.0;

  /// Whether the volume keys run their mapped actions (master on/off — AC-A1).
  final bool volumeKeysEnabled;

  /// The action volume-**up** runs while reading (default [ReaderAction.scrollUp]).
  final ReaderAction volumeUpAction;

  /// The action volume-**down** runs while reading (default
  /// [ReaderAction.scrollDown]).
  final ReaderAction volumeDownAction;

  /// The tap-grid column count (default [defaultColumns]). Stored so a future
  /// grid resize makes a stale persisted map detectable (the codec resets it
  /// rather than mis-indexing — TC-A-CODEC-003).
  final int tapGridColumns;

  /// The tap-grid row count (default [defaultRows]).
  final int tapGridRows;

  /// Row-major single-tap actions, one per cell (length `cols * rows`).
  final List<ReaderAction> tapSingleActions;

  /// Row-major double-tap actions, one per cell (length `cols * rows`).
  final List<ReaderAction> tapDoubleActions;

  /// The in-app dimmer level: `1.0` = no dim (scrim transparent), down to the
  /// [brightnessMin] floor. Always within `[brightnessMin, brightnessMax]`
  /// (clamped on construction/[copyWith]).
  final double brightness;

  /// The number of cells in the grid (`tapGridColumns * tapGridRows`).
  int get cellCount => tapGridColumns * tapGridRows;

  /// The row-major index of the **center** cell for a `cols`×`rows` grid:
  /// `(rows ~/ 2) * cols + (cols ~/ 2)` (= 45 for 10×9). The single home of the
  /// center formula — the [defaults] map and the tests both pin to it.
  static int centerIndex(int cols, int rows) =>
      (rows ~/ 2) * cols + (cols ~/ 2);

  /// The hardcoded spec default: a 10×9 grid with **every** cell `none` except
  /// the center single-tap = [ReaderAction.toggleControls]; volume keys on with
  /// up=scrollUp / down=scrollDown; brightness 1.0 (no dim). The single home of
  /// the default-map invariant (AC-A2a). A factory (not a `const` field) because
  /// it materialises the two 90-element lists.
  factory ReaderControlsConfig.defaults() => ReaderControlsConfig(
        volumeKeysEnabled: true,
        volumeUpAction: ReaderAction.scrollUp,
        volumeDownAction: ReaderAction.scrollDown,
        tapGridColumns: defaultColumns,
        tapGridRows: defaultRows,
        tapSingleActions: defaultSingleMap(defaultColumns, defaultRows),
        tapDoubleActions: defaultDoubleMap(defaultColumns, defaultRows),
        brightness: brightnessMax,
      );

  /// The default **single-tap** map for a [cols]×[rows] grid: all `none` except
  /// the center cell = [ReaderAction.toggleControls]. Used by [defaults] and by
  /// the codec when it must rebuild a stale/malformed map for given dims.
  static List<ReaderAction> defaultSingleMap(int cols, int rows) {
    final center = centerIndex(cols, rows);
    return List<ReaderAction>.generate(
      cols * rows,
      (i) => i == center ? ReaderAction.toggleControls : ReaderAction.none,
      growable: false,
    );
  }

  /// The default **double-tap** map for a [cols]×[rows] grid: every cell `none`.
  static List<ReaderAction> defaultDoubleMap(int cols, int rows) =>
      List<ReaderAction>.filled(
        cols * rows,
        ReaderAction.none,
        growable: false,
      );

  /// Whether **any** tap cell (single OR double) maps to
  /// [ReaderAction.toggleControls] (true for [defaults], false once every cell
  /// is cleared — TC-A-CFG-002). Note the user can never be locked out of the
  /// overlay even when this is false: a single tap on any UNCONFIGURED cell
  /// falls back to [ReaderAction.toggleControls] (the P2 fallback), so the
  /// controls are always summonable.
  bool get anyCellMapsToToggleControls =>
      tapSingleActions.contains(ReaderAction.toggleControls) ||
      tapDoubleActions.contains(ReaderAction.toggleControls);

  /// The action for [cellIndex] — its double-tap action when [isDouble], else
  /// its single-tap action. An out-of-range index resolves to
  /// [ReaderAction.none] (defensive; the runtime always passes a clamped index
  /// from `cellForLocal`).
  ReaderAction actionForCell(int cellIndex, {required bool isDouble}) {
    final map = isDouble ? tapDoubleActions : tapSingleActions;
    if (cellIndex < 0 || cellIndex >= map.length) return ReaderAction.none;
    return map[cellIndex];
  }

  /// The set of grid cells **4-connected** to [index] that share its exact
  /// `(single, double)` action pair (P5 / AC-P5d) — the editor's "this area".
  ///
  /// A breadth-first flood-fill from [index] over the orthogonal neighbours
  /// (up/down/left/right — no diagonals), bounded to the `tapGridColumns ×
  /// tapGridRows` grid: a neighbour joins the area iff its single AND double
  /// action both equal the seed cell's. So a contiguous block of identically-
  /// mapped cells floods fully, while a different action (or even a difference
  /// in only the *double* map) walls the region off. An out-of-range [index]
  /// returns the empty set (defensive — the editor always passes a `cellForLocal`
  /// index).
  ///
  /// A **derived** method (not a stored field) — it is NOT part of [props] /
  /// [copyWith], so it never affects equality or persistence; it is pure (no
  /// Flutter/Drift) so it stays unit-testable like the other reader primitives.
  Set<int> connectedAreaOf(int index) {
    if (index < 0 || index >= cellCount) return const <int>{};
    final cols = tapGridColumns;
    final rows = tapGridRows;
    final seedSingle = tapSingleActions[index];
    final seedDouble = tapDoubleActions[index];

    bool matches(int i) =>
        tapSingleActions[i] == seedSingle && tapDoubleActions[i] == seedDouble;

    final area = <int>{index};
    final queue = <int>[index];
    while (queue.isNotEmpty) {
      final cell = queue.removeLast();
      final col = cell % cols;
      final row = cell ~/ cols;
      // The four orthogonal neighbours, each guarded against wrapping a row
      // edge (left/right) or leaving the grid (top/bottom).
      final neighbours = <int>[
        if (col > 0) cell - 1, // left
        if (col < cols - 1) cell + 1, // right
        if (row > 0) cell - cols, // up
        if (row < rows - 1) cell + cols, // down
      ];
      for (final n in neighbours) {
        if (!area.contains(n) && matches(n)) {
          area.add(n);
          queue.add(n);
        }
      }
    }
    return area;
  }

  ReaderControlsConfig copyWith({
    bool? volumeKeysEnabled,
    ReaderAction? volumeUpAction,
    ReaderAction? volumeDownAction,
    int? tapGridColumns,
    int? tapGridRows,
    List<ReaderAction>? tapSingleActions,
    List<ReaderAction>? tapDoubleActions,
    double? brightness,
  }) =>
      ReaderControlsConfig(
        volumeKeysEnabled: volumeKeysEnabled ?? this.volumeKeysEnabled,
        volumeUpAction: volumeUpAction ?? this.volumeUpAction,
        volumeDownAction: volumeDownAction ?? this.volumeDownAction,
        tapGridColumns: tapGridColumns ?? this.tapGridColumns,
        tapGridRows: tapGridRows ?? this.tapGridRows,
        tapSingleActions: tapSingleActions ?? this.tapSingleActions,
        tapDoubleActions: tapDoubleActions ?? this.tapDoubleActions,
        brightness: brightness ?? this.brightness,
      );

  /// Clamps a raw [value] into `[brightnessMin, brightnessMax]` — the single
  /// home of the floor/ceiling (AC-A4).
  static double _clampBrightness(double value) =>
      value.clamp(brightnessMin, brightnessMax).toDouble();

  @override
  List<Object?> get props => [
        volumeKeysEnabled,
        volumeUpAction,
        volumeDownAction,
        tapGridColumns,
        tapGridRows,
        tapSingleActions,
        tapDoubleActions,
        brightness,
      ];
}
