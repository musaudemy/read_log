/// Pure tap-grid geometry for the configurable tap-zone surface (Epic A / G2).
///
/// [cellForLocal] is the **single** mapping from a local tap point to a
/// row-major cell index, shared by the runtime tap dispatch and the editor
/// preview so they always agree on which cell a screen location addresses
/// (TC-A-TAP-006). It depends only on `dart:ui`'s [Size] (a value type) — no
/// widget/Flutter-binding import — so it stays unit-testable as a plain
/// `test(...)` like the other pure reader primitives (`synthetic_pages.dart`).
library;

import 'dart:ui' show Size;

/// The cell index for a local tap at ([dx], [dy]) within a [size] box split into
/// a [cols]×[rows] grid, **row-major** (`index = row * cols + col`).
///
/// The grid spans the **full tap box** [size] (the runtime ignores the reading
/// margin; the editor preview renders the grid in the same box — AC-A2b). The
/// result is always clamped into `[0, cols*rows)`:
///
///  * a point inside the box maps to its cell;
///  * a point **on** a vertical/horizontal boundary belongs to the **higher**
///    cell (the convention the editor shares) — e.g. `dx == cellWidth` is col 1;
///  * an **out-of-box** point (negative, or ≥ the extent — including jitter just
///    outside the canvas) clamps to the nearest **edge** cell rather than
///    throwing or returning a negative / out-of-range index (TC-A-CELL-003).
///
/// [cols] and [rows] must be ≥ 1 (the only valid grid). A zero-area [size]
/// degrades gracefully to cell 0 (no division by a zero extent).
int cellForLocal(double dx, double dy, Size size, int cols, int rows) {
  assert(cols >= 1, 'cols must be >= 1');
  assert(rows >= 1, 'rows must be >= 1');

  final col = _axisCell(dx, size.width, cols);
  final row = _axisCell(dy, size.height, rows);
  return row * cols + col;
}

/// The clamped grid coordinate along one axis: the `floor(position / cellExtent)`
/// bucket, clamped to `[0, count)`. A boundary (`position == k * cellExtent`)
/// lands in the higher bucket `k` by the floor rule. A non-positive [extent]
/// (zero-area box) collapses to bucket 0.
int _axisCell(double position, double extent, int count) {
  if (extent <= 0) return 0;
  if (position < 0) return 0;
  if (position >= extent) return count - 1;
  final cellExtent = extent / count;
  final index = position ~/ cellExtent;
  // Guard the exact far-edge / FP rounding so the index never reaches `count`.
  return index < 0
      ? 0
      : index >= count
          ? count - 1
          : index;
}
