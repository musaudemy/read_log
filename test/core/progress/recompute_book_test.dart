// ProgressEngine.recomputeBook specs (test-specs §2.7.4 — TC-R7-RECMP-001..005).
//
// The single per-book recompute walk (C6 / L9 / AC-NF5): pure, no DB, no files.
// Lifted out of the old backup_service inline walk; called by the v3 backup
// import. These specs pin its contract independently of the import.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/progress/progress_engine.dart';

void main() {
  group('ProgressEngine.recomputeBook', () {
    test(
        'TC-R7-RECMP-001: forward walk — per-day deltas, currentPage, finished',
        () {
      // startPage 0; entries end 40, 90, 90 → deltas [40, 50, 0].
      final r = ProgressEngine.recomputeBook(
        startPage: 0,
        totalPages: 100,
        orderedEndPages: const [40, 90, 90],
      );
      expect(r.perEntryPagesRead, [40, 50, 0]);
      expect(r.currentPage, 90);
      // 90 < 100 ⇒ not finished.
      expect(r.finished, isFalse);
    });

    test(
        'TC-R7-RECMP-001b: finished iff lastEnd >= total (same walk, lower total)',
        () {
      final r = ProgressEngine.recomputeBook(
        startPage: 0,
        totalPages: 90,
        orderedEndPages: const [40, 90, 90],
      );
      expect(r.perEntryPagesRead, [40, 50, 0]);
      expect(r.currentPage, 90);
      expect(r.finished, isTrue);
    });

    test('TC-R7-RECMP-002: downward correction clamps to 0; currentPage=max',
        () {
      // end 90 then 55: second delta max(0, 55-90) == 0; currentPage = max(start,
      // lastEnd) = max(0, 55) = 55 (currentPage follows the LAST endPage, not the
      // peak — mirrors the un-finish-on-correction rule).
      final r = ProgressEngine.recomputeBook(
        startPage: 0,
        totalPages: 100,
        orderedEndPages: const [90, 55],
      );
      expect(r.perEntryPagesRead, [90, 0]);
      expect(r.currentPage, 55);
      expect(r.finished, isFalse);
    });

    test(
        'TC-R7-RECMP-003: start page is never counted (first delta from start)',
        () {
      // startPage 20; first entry endPage 20 ⇒ delta 0.
      final r = ProgressEngine.recomputeBook(
        startPage: 20,
        totalPages: 300,
        orderedEndPages: const [20, 60],
      );
      expect(r.perEntryPagesRead, [0, 40]);
      expect(r.currentPage, 60);
    });

    test('TC-R7-RECMP-004: finished at tail — lastEnd == total', () {
      final r = ProgressEngine.recomputeBook(
        startPage: 0,
        totalPages: 200,
        orderedEndPages: const [120, 200],
      );
      expect(r.perEntryPagesRead, [120, 80]);
      expect(r.currentPage, 200);
      expect(r.finished, isTrue);
    });

    test('no entries → currentPage == startPage, not finished, empty deltas',
        () {
      final r = ProgressEngine.recomputeBook(
        startPage: 15,
        totalPages: 100,
        orderedEndPages: const [],
      );
      expect(r.perEntryPagesRead, isEmpty);
      expect(r.currentPage, 15);
      expect(r.finished, isFalse);
    });

    test('TC-R7-RECMP-005: recompute reuses the single pagesReadForDay clamp',
        () {
      // Cross-check: every recomputed delta equals pagesReadForDay applied to the
      // same baseline progression — proving recomputeBook does not introduce a
      // second clamp (AC-NF5). If recomputeBook had its own max(0,…), this could
      // diverge; it must not.
      const start = 5;
      const ends = [5, 30, 12, 12, 80];
      final r = ProgressEngine.recomputeBook(
        startPage: start,
        totalPages: 80,
        orderedEndPages: ends,
      );
      var baseline = start;
      final expected = <int>[];
      for (final e in ends) {
        expected.add(
          ProgressEngine.pagesReadForDay(baseline: baseline, endPage: e),
        );
        baseline = e;
      }
      expect(r.perEntryPagesRead, expected);
      expect(r.finished, isTrue); // last end 80 == total
    });
  });
}
