// A0 — `ReaderControlsConfig` specs (TC-A-CFG-001/002/003). Pure unit tests.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';

void main() {
  group('ReaderControlsConfig.defaults (A0 / AC-A2a)', () {
    test('TC-A-CFG-001 defaults match the spec default map', () {
      final cfg = ReaderControlsConfig.defaults();

      // Grid dimensions + map lengths.
      expect(cfg.tapGridColumns, 10);
      expect(cfg.tapGridRows, 9);
      expect(cfg.tapSingleActions, hasLength(90));
      expect(cfg.tapDoubleActions, hasLength(90));

      // Volume + brightness scalars.
      expect(cfg.volumeKeysEnabled, isTrue);
      expect(cfg.volumeUpAction, ReaderAction.scrollUp);
      expect(cfg.volumeDownAction, ReaderAction.scrollDown);
      expect(cfg.brightness, 1.0);

      // Exactly ONE single cell is non-none, and it is toggleControls at the
      // documented center index (rows~/2)*cols + (cols~/2) == 4*10+5 == 45.
      final nonNoneSingle = [
        for (var i = 0; i < cfg.tapSingleActions.length; i++)
          if (cfg.tapSingleActions[i] != ReaderAction.none) i,
      ];
      expect(nonNoneSingle, [45]);
      expect(ReaderControlsConfig.centerIndex(10, 9), 45);
      expect(cfg.tapSingleActions[45], ReaderAction.toggleControls);

      // ALL double-tap cells are none.
      expect(
        cfg.tapDoubleActions.every((a) => a == ReaderAction.none),
        isTrue,
      );
    });

    test(
        'TC-A-CFG-002 anyCellMapsToToggleControls true for default, false when '
        'cleared', () {
      final cfg = ReaderControlsConfig.defaults();
      expect(cfg.anyCellMapsToToggleControls, isTrue);

      // Force every cell (single + double) to none.
      final cleared = cfg.copyWith(
        tapSingleActions:
            List<ReaderAction>.filled(cfg.cellCount, ReaderAction.none),
        tapDoubleActions:
            List<ReaderAction>.filled(cfg.cellCount, ReaderAction.none),
      );
      expect(cleared.anyCellMapsToToggleControls, isFalse);
    });

    test('TC-A-CFG-003 brightness is constrained to [0.15, 1.0]', () {
      final cfg = ReaderControlsConfig.defaults();

      // Below the floor clamps to 0.15; above the ceiling clamps to 1.0.
      expect(cfg.copyWith(brightness: 0.0).brightness, 0.15);
      expect(cfg.copyWith(brightness: 2.0).brightness, 1.0);

      // An in-range value is preserved exactly.
      expect(cfg.copyWith(brightness: 0.5).brightness, 0.5);

      // The floor/ceiling also apply on direct construction.
      expect(
        ReaderControlsConfig.defaults().copyWith(brightness: -1.0).brightness,
        0.15,
      );
    });

    test('actionForCell reads single vs double maps; out-of-range → none', () {
      final cfg = ReaderControlsConfig.defaults();
      expect(
        cfg.actionForCell(45, isDouble: false),
        ReaderAction.toggleControls,
      );
      expect(cfg.actionForCell(45, isDouble: true), ReaderAction.none);
      expect(cfg.actionForCell(0, isDouble: false), ReaderAction.none);
      // Defensive bounds.
      expect(cfg.actionForCell(-1, isDouble: false), ReaderAction.none);
      expect(cfg.actionForCell(999, isDouble: false), ReaderAction.none);
    });
  });

  // ===========================================================================
  // connectedAreaOf — the pure 4-connected flood-fill over cells sharing the
  // tapped cell's (single, double) action pair (P5 / AC-P5d). The editor's
  // "Reset this area" clears the returned set to none. Pure: no Flutter import,
  // no field on the config — a derived method only.
  // ===========================================================================

  group('connectedAreaOf (P5 / AC-P5d flood-fill)', () {
    /// Builds a tiny [cols]×[rows] config whose single map is [single] and whose
    /// double map is all-none (unless [double] is given). Lengths must match.
    ReaderControlsConfig grid(
      int cols,
      int rows,
      List<ReaderAction> single, {
      List<ReaderAction>? double,
    }) {
      assert(single.length == cols * rows, 'single must be cols*rows');
      return ReaderControlsConfig.defaults().copyWith(
        tapGridColumns: cols,
        tapGridRows: rows,
        tapSingleActions: single,
        tapDoubleActions:
            double ?? List<ReaderAction>.filled(cols * rows, ReaderAction.none),
      );
    }

    test('a single isolated assigned cell → just itself', () {
      // 3×3, only the center (index 4) is scrollDown; its 4-neighbours differ.
      final single = List<ReaderAction>.filled(9, ReaderAction.none);
      single[4] = ReaderAction.scrollDown;
      final cfg = grid(3, 3, single);
      expect(cfg.connectedAreaOf(4), {4});
    });

    test('a contiguous block of the same action pair → the whole block', () {
      // 4×3 grid. The top row (0,1,2,3) all = scrollUp; the rest none.
      final single = List<ReaderAction>.filled(12, ReaderAction.none);
      for (final i in [0, 1, 2, 3]) {
        single[i] = ReaderAction.scrollUp;
      }
      final cfg = grid(4, 3, single);
      // Tapping any cell of the run floods to the whole contiguous run.
      expect(cfg.connectedAreaOf(0), {0, 1, 2, 3});
      expect(cfg.connectedAreaOf(2), {0, 1, 2, 3});
    });

    test('an L-shaped contiguous region floods fully (4-connectivity)', () {
      // 3×3: cells 0,3,6 (left column) + 7,8 (bottom-right) all scrollDown.
      //   0 . .
      //   3 . .
      //   6 7 8
      final single = List<ReaderAction>.filled(9, ReaderAction.none);
      for (final i in [0, 3, 6, 7, 8]) {
        single[i] = ReaderAction.scrollDown;
      }
      final cfg = grid(3, 3, single);
      expect(cfg.connectedAreaOf(0), {0, 3, 6, 7, 8});
      expect(cfg.connectedAreaOf(8), {0, 3, 6, 7, 8});
    });

    test(
        'two same-action blocks split by a different cell → only the tapped '
        'block', () {
      // 5×1 row: [scrollUp, scrollUp, none, scrollUp, scrollUp].
      final single = [
        ReaderAction.scrollUp,
        ReaderAction.scrollUp,
        ReaderAction.none,
        ReaderAction.scrollUp,
        ReaderAction.scrollUp,
      ];
      final cfg = grid(5, 1, single);
      expect(cfg.connectedAreaOf(0), {0, 1});
      expect(cfg.connectedAreaOf(4), {3, 4});
      // The separating none cell floods only the none cell (its neighbours are
      // both scrollUp, a different pair).
      expect(cfg.connectedAreaOf(2), {2});
    });

    test(
        'two same-action blocks split by a DIAGONAL-only touch stay separate '
        '(no 8-connectivity)', () {
      // 2×2: top-left (0) + bottom-right (3) = scrollUp; the off-diagonal none.
      //   U .
      //   . U
      final single = [
        ReaderAction.scrollUp,
        ReaderAction.none,
        ReaderAction.none,
        ReaderAction.scrollUp,
      ];
      final cfg = grid(2, 2, single);
      // 0 and 3 touch only diagonally → NOT connected (4-connectivity).
      expect(cfg.connectedAreaOf(0), {0});
      expect(cfg.connectedAreaOf(3), {3});
    });

    test('the pair is BOTH single AND double — a double-only difference splits',
        () {
      // 3×1 row, all single = scrollUp, but the middle double differs.
      final single = List<ReaderAction>.filled(3, ReaderAction.scrollUp);
      final double = [
        ReaderAction.none,
        ReaderAction.toggleDayNight, // middle's double differs
        ReaderAction.none,
      ];
      final cfg = grid(3, 1, single, double: double);
      // 0 and 2 share (scrollUp, none) but are separated by cell 1
      // (scrollUp, toggleDayNight) — a different PAIR — so neither floods to it.
      expect(cfg.connectedAreaOf(0), {0});
      expect(cfg.connectedAreaOf(2), {2});
      expect(cfg.connectedAreaOf(1), {1});
    });

    test('edges + corners flood within the grid bounds only', () {
      // 3×3 all-none → the whole grid is ONE connected none-region.
      final cfg = grid(3, 3, List<ReaderAction>.filled(9, ReaderAction.none));
      // A corner tap floods the entire same-pair (all none) region.
      expect(cfg.connectedAreaOf(0), {0, 1, 2, 3, 4, 5, 6, 7, 8});
      // Bottom-right corner identical region.
      expect(cfg.connectedAreaOf(8), {0, 1, 2, 3, 4, 5, 6, 7, 8});
    });

    test(
        'an all-none default grid → the connected none-region is the whole grid',
        () {
      final cfg = ReaderControlsConfig.defaults().copyWith(
        tapGridColumns: 2,
        tapGridRows: 2,
        tapSingleActions: List<ReaderAction>.filled(4, ReaderAction.none),
        tapDoubleActions: List<ReaderAction>.filled(4, ReaderAction.none),
      );
      expect(cfg.connectedAreaOf(0), {0, 1, 2, 3});
    });

    test('an out-of-range index → empty set (defensive)', () {
      final cfg = grid(3, 3, List<ReaderAction>.filled(9, ReaderAction.none));
      expect(cfg.connectedAreaOf(-1), isEmpty);
      expect(cfg.connectedAreaOf(9), isEmpty);
      expect(cfg.connectedAreaOf(100), isEmpty);
    });

    test('the default 10×9 grid: the center toggle cell is isolated', () {
      final cfg = ReaderControlsConfig.defaults();
      // The center single = toggleControls (double none) — its 4-neighbours are
      // all (none, none), a different pair — so the area is just the center.
      expect(cfg.connectedAreaOf(45), {45});
    });
  });
}
