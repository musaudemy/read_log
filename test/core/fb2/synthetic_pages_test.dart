// Unit specs for the pure synthetic-page engine (test-specs sp-r2 §2.2.3).
// Deterministic, device-independent, 100% line coverage target. No Flutter/Drift.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';

void main() {
  group('totalPages — ceil(totalChars / pageSize), empty-book floor', () {
    test('TC-R2-PAGE-001 exact multiple → 2', () {
      expect(SyntheticPages.totalPages(3000), 2);
    });

    test('TC-R2-PAGE-002 non-multiple → 3 (ceil)', () {
      // 2*2285 + 1 == 4571 → ceil(4571 / 2285) == 3.
      expect(SyntheticPages.totalPages(4571), 3);
    });

    test('one char → 1 page', () {
      expect(SyntheticPages.totalPages(1), 1);
    });

    test('exactly pageSize → 1 page', () {
      expect(SyntheticPages.totalPages(SyntheticPages.pageSize), 1);
    });

    test('TC-R2-PAGE-008 empty / 0-char book → totalPages == 1 (>= 1 floor)',
        () {
      expect(SyntheticPages.totalPages(0), 1);
      expect(SyntheticPages.totalPages(-5), 1, reason: 'negative also floors');
    });
  });

  group('pageForOffset — floor(offset / pageSize), clamped to [0, last]', () {
    test('TC-R2-PAGE-003 offset 0 → page 0', () {
      expect(SyntheticPages.pageForOffset(0, totalChars: 3000), 0);
    });

    test('TC-R2-PAGE-004 offset == exact multiple (2285) → page 1', () {
      expect(SyntheticPages.pageForOffset(2285, totalChars: 3000), 1);
    });

    test('TC-R2-PAGE-005 offset mid-page (2999) → page 1', () {
      expect(SyntheticPages.pageForOffset(2999, totalChars: 3000), 1);
    });

    test('TC-R2-PAGE-006 last char (2999 of 3000) → last page index == 1', () {
      const totalChars = 3000;
      final last = SyntheticPages.totalPages(totalChars) - 1;
      expect(SyntheticPages.pageForOffset(2999, totalChars: totalChars), 1);
      expect(SyntheticPages.pageForOffset(2999, totalChars: totalChars), last);
    });

    test('offset == totalChars clamps to last page (not one past)', () {
      // floor(3000/2285) == 1; totalPages-1 == 1 → stays at 1 (no over-run).
      expect(SyntheticPages.pageForOffset(3000, totalChars: 3000), 1);
    });

    test('negative offset clamps to page 0', () {
      expect(SyntheticPages.pageForOffset(-10, totalChars: 3000), 0);
    });

    test('empty book: any offset maps to page 0', () {
      expect(SyntheticPages.pageForOffset(0, totalChars: 0), 0);
      expect(SyntheticPages.pageForOffset(999, totalChars: 0), 0);
    });
  });

  group('offsetForPage — page * pageSize', () {
    test('page 0 → offset 0', () {
      expect(SyntheticPages.offsetForPage(0), 0);
    });

    test('page 2 → offset 4570', () {
      expect(SyntheticPages.offsetForPage(2), 4570); // 2 * 2285
    });

    test('negative page clamps to offset 0', () {
      expect(SyntheticPages.offsetForPage(-3), 0);
    });

    test('TC-R2-PAGE-007 offsetForPage→pageForOffset round-trips to the page',
        () {
      const totalChars = 10000; // 7 pages
      for (var page = 0; page < SyntheticPages.totalPages(totalChars); page++) {
        final offset = SyntheticPages.offsetForPage(page);
        expect(
          SyntheticPages.pageForOffset(offset, totalChars: totalChars),
          page,
          reason: 'round-trip failed for page $page',
        );
      }
    });
  });

  group('isFinishedAtOffset — furthest confirmed offset reaches totalChars',
      () {
    test('TC-R2-PAGE-010 confirmedOffset == totalChars → finished', () {
      expect(
        SyntheticPages.isFinishedAtOffset(3000, totalChars: 3000),
        isTrue,
      );
    });

    test('offset past totalChars → finished', () {
      expect(
        SyntheticPages.isFinishedAtOffset(3500, totalChars: 3000),
        isTrue,
      );
    });

    test('offset short of totalChars → not finished', () {
      expect(
        SyntheticPages.isFinishedAtOffset(2999, totalChars: 3000),
        isFalse,
      );
    });

    test('empty book (totalChars 0) is never "finished"', () {
      expect(SyntheticPages.isFinishedAtOffset(0, totalChars: 0), isFalse);
    });
  });

  group('determinism + invariants', () {
    test('TC-R2-PAGE-009 same inputs → byte-identical mapping across runs', () {
      const totalChars = 87654;
      List<int> mapOnce() => [
            for (var o = 0; o <= totalChars; o += 137)
              SyntheticPages.pageForOffset(o, totalChars: totalChars),
          ];
      expect(mapOnce(), equals(mapOnce()));
    });

    test('TC-R2-PAGE-PROP-001 page in [0, totalPages-1], monotonic in offset',
        () {
      final rng = Random(20260605); // fixed seed → deterministic
      for (var i = 0; i < 300; i++) {
        final totalChars = 1 + rng.nextInt(1000000);
        final last = SyntheticPages.totalPages(totalChars) - 1;
        final offset = rng.nextInt(totalChars + 1); // [0, totalChars]
        final page =
            SyntheticPages.pageForOffset(offset, totalChars: totalChars);
        expect(page, greaterThanOrEqualTo(0));
        expect(page, lessThanOrEqualTo(last));

        // Monotonic non-decreasing: a larger in-range offset never yields a
        // smaller page.
        final more = min(offset + rng.nextInt(5000), totalChars);
        final pageMore =
            SyntheticPages.pageForOffset(more, totalChars: totalChars);
        expect(pageMore, greaterThanOrEqualTo(page));
      }
    });
  });
}
