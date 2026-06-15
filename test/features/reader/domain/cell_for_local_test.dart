// A2 (foundation) — `cellForLocal` hit-math specs (TC-A-CELL-001..005). Pure
// unit tests over `dart:ui`'s Size (no widget pump).
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';
import 'package:read_log/features/reader/domain/reader_tap_geometry.dart';

void main() {
  // A 1000×900 box split 10×9 → each cell is exactly 100×100.
  const size = Size(1000, 900);
  const cols = 10;
  const rows = 9;

  group('cellForLocal (AC-A2b)', () {
    test('TC-A-CELL-001 interior points map to the correct row-major index',
        () {
      expect(cellForLocal(50, 50, size, cols, rows), 0); // col 0, row 0
      expect(cellForLocal(150, 50, size, cols, rows), 1); // col 1, row 0
      expect(cellForLocal(550, 450, size, cols, rows), 45); // col 5, row 4
      expect(cellForLocal(950, 850, size, cols, rows), 89); // col 9, row 8
    });

    test('TC-A-CELL-002 cell boundaries belong to the higher cell', () {
      // A vertical boundary at x==100 belongs to col 1 (the higher cell).
      expect(cellForLocal(100, 50, size, cols, rows), 1); // col 1, row 0
      // A horizontal boundary at y==100 belongs to row 1.
      expect(cellForLocal(50, 100, size, cols, rows), 10); // col 0, row 1
    });

    test('TC-A-CELL-003 out-of-box taps clamp to the nearest edge cell', () {
      // Top-left beyond origin → cell 0.
      expect(cellForLocal(-30, -30, size, cols, rows), 0);
      // Far right past the width, top row → col 9, row 0 → index 9.
      expect(cellForLocal(2000, 50, size, cols, rows), 9);
      // Far below the height, left col → col 0, row 8 → index 80.
      expect(cellForLocal(50, 5000, size, cols, rows), 80);
      // The exact far corner (width,height) → bottom-right cell 89.
      expect(cellForLocal(1000, 900, size, cols, rows), 89);

      // Never negative, never >= 90, never throws — sweep a few jitter points.
      for (final p in const [
        Offset(-1, -1),
        Offset(1001, 901),
        Offset(0, 0),
        Offset(999.999, 899.999),
      ]) {
        final idx = cellForLocal(p.dx, p.dy, size, cols, rows);
        expect(idx, inInclusiveRange(0, cols * rows - 1));
      }
    });

    test('TC-A-CELL-004 index reconciles with the codec list order', () {
      final cfg = ReaderControlsConfig.defaults();
      // The center cell index from cellForLocal at the box center.
      final centerIdx = cellForLocal(500, 450, size, cols, rows);
      expect(centerIdx, 45);
      // The same index addresses the default-map's toggleControls slot.
      expect(cfg.tapSingleActions[centerIdx], ReaderAction.toggleControls);
    });

    test(
        'TC-A-CELL-005 the grid spans the full tap box (ignores reading margin)',
        () {
      // The runtime tap box is the FULL canvas Size (no margin subtraction). A
      // tap at the box's left edge resolves to col 0 — not offset by any margin.
      expect(cellForLocal(0, 450, size, cols, rows), 40); // col 0, row 4
      // The left edge of a row is always col 0 regardless of where a reading
      // margin would otherwise inset the text.
      expect(cellForLocal(0, 0, size, cols, rows) % cols, 0);
    });
  });
}
