// Unit specs for the pure progress engine (SP-04, test-specs §3.1–3.4).
// Table-driven, deterministic, no clock/Flutter/Drift. Written test-first (TDD).
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/progress/progress_engine.dart';

void main() {
  group('pagesReadForDay — max(0, endPage - baseline) [§3.1]', () {
    // (id, baseline, endPage, expected)
    const cases = <(String, int, int, int)>[
      ('TC-ENG-001 normal forward read', 50, 90, 40),
      ('TC-ENG-002 baseline NOT counted', 50, 50, 0),
      ('TC-ENG-003 first-ever read at start page', 20, 20, 0),
      ('TC-ENG-004 downward correction -> no negative', 90, 55, 0),
      ('TC-ENG-005 untouched book', 0, 0, 0),
      ('TC-ENG-006 whole book in one day', 0, 412, 412),
      ('TC-ENG-007 defensive negative baseline (math holds)', -5, 10, 15),
    ];

    for (final (id, baseline, endPage, expected) in cases) {
      test(id, () {
        expect(
          ProgressEngine.pagesReadForDay(baseline: baseline, endPage: endPage),
          expected,
        );
      });
    }

    test('TC-ENG-PROP-001 result is ALWAYS >= 0; forward delta exact', () {
      final rng = Random(424242);
      for (var i = 0; i < 500; i++) {
        final baseline = rng.nextInt(10001); // [0,10000]
        final endPage = rng.nextInt(10001);
        final result = ProgressEngine.pagesReadForDay(
          baseline: baseline,
          endPage: endPage,
        );
        final reason = 'baseline=$baseline endPage=$endPage';
        expect(result, greaterThanOrEqualTo(0), reason: reason);
        if (endPage >= baseline) {
          expect(result, endPage - baseline, reason: reason);
        } else {
          expect(result, 0, reason: reason);
        }
      }
    });
  });

  group('dailyTotal — sum of per-book pages read [§3.2]', () {
    test('TC-ENG-DAILY-001 two books today', () {
      expect(ProgressEngine.dailyTotal(const [40, 10]), 50);
    });
    test('TC-ENG-DAILY-002 no reading today -> 0', () {
      expect(ProgressEngine.dailyTotal(const <int>[]), 0);
    });
    test('TC-ENG-DAILY-003 corrected-to-0 book contributes nothing', () {
      expect(ProgressEngine.dailyTotal(const [35, 10, 0]), 45);
    });
    test('TC-ENG-DAILY-004 no overflow at scale', () {
      expect(ProgressEngine.dailyTotal(const [412, 443, 112]), 967);
    });
  });

  group('progressFraction — clamp 0.0..1.0, zero-guard [§3.3 / Q2]', () {
    test('0/412 -> 0.0', () {
      expect(ProgressEngine.progressFraction(0, 412), 0.0);
    });
    test('206/412 -> ~0.5', () {
      expect(ProgressEngine.progressFraction(206, 412), closeTo(0.5, 1e-9));
    });
    test('412/412 -> 1.0', () {
      expect(ProgressEngine.progressFraction(412, 412), 1.0);
    });
    test('500/412 -> clamp high 1.0', () {
      expect(ProgressEngine.progressFraction(500, 412), 1.0);
    });
    test('-10/412 -> clamp low 0.0', () {
      expect(ProgressEngine.progressFraction(-10, 412), 0.0);
    });
    test('totalPages 0 -> 0.0 (no divide-by-zero)', () {
      expect(ProgressEngine.progressFraction(0, 0), 0.0);
      expect(ProgressEngine.progressFraction(50, 0), 0.0);
    });
    test('negative totalPages -> 0.0', () {
      expect(ProgressEngine.progressFraction(10, -5), 0.0);
    });
    test('PROP fraction always in [0.0, 1.0] for total>0', () {
      final rng = Random(7);
      for (var i = 0; i < 300; i++) {
        final total = rng.nextInt(5000) + 1; // >0
        final current = rng.nextInt(10001) - 2000; // can be negative/over
        final f = ProgressEngine.progressFraction(current, total);
        expect(f, greaterThanOrEqualTo(0.0));
        expect(f, lessThanOrEqualTo(1.0));
      }
    });
  });

  group('progressPercent — clamp 0..100, zero-guard [§3.3]', () {
    // (id, current, total, expected)
    const cases = <(String, int, int, int)>[
      ('TC-ENG-PCT-001 (0,412)', 0, 412, 0),
      ('TC-ENG-PCT-002 (206,412)', 206, 412, 50),
      ('TC-ENG-PCT-003 (412,412)', 412, 412, 100),
      ('TC-ENG-PCT-004 over-page -> 100', 500, 412, 100),
      ('TC-ENG-PCT-005 negative -> 0', -10, 412, 0),
      ('TC-ENG-PCT-006 (0,0) zero-guard', 0, 0, 0),
      ('TC-ENG-PCT-007 (50,0) guard regardless', 50, 0, 0),
    ];
    for (final (id, current, total, expected) in cases) {
      test(id, () {
        expect(ProgressEngine.progressPercent(current, total), expected);
      });
    }

    test('TC-ENG-PCT-PROP-001 percent always in [0,100] for total>0', () {
      final rng = Random(99);
      for (var i = 0; i < 300; i++) {
        final total = rng.nextInt(5000) + 1;
        final current = rng.nextInt(10001) - 2000;
        final p = ProgressEngine.progressPercent(current, total);
        expect(
          p,
          inInclusiveRange(0, 100),
          reason: 'current=$current total=$total',
        );
      }
    });
  });

  group('isFinished — total>0 && current>=total [§3.4 / Q3]', () {
    test('TC-ENG-FIN-001 one page short -> false', () {
      expect(ProgressEngine.isFinished(411, 412), isFalse);
    });
    test('TC-ENG-FIN-002 exactly total -> true', () {
      expect(ProgressEngine.isFinished(412, 412), isTrue);
    });
    test('TC-ENG-FIN-003 beyond total -> true', () {
      expect(ProgressEngine.isFinished(500, 412), isTrue);
    });
    test('TC-ENG-FIN-004 (0,412) -> false', () {
      expect(ProgressEngine.isFinished(0, 412), isFalse);
    });
    // Authoritative Q3 (readlog-mvp "Resolved spec questions"):
    // isFinished(_, totalPages<=0) -> false. This overrides SP-04 body's
    // bare currentPage>=totalPages reading of TC-ENG-FIN-005.
    test('TC-ENG-FIN-005 totalPages 0 -> false (invalid book guarded)', () {
      expect(ProgressEngine.isFinished(0, 0), isFalse);
    });
    test('negative totalPages -> false', () {
      expect(ProgressEngine.isFinished(10, -1), isFalse);
    });
  });

  group('isValidPage — startPage <= page <= totalPages [§3.5]', () {
    // (id, page, startPage, totalPages, expected)
    const cases = <(String, int, int, int, bool)>[
      ('TC-VAL-001 at start', 20, 20, 300, true),
      ('TC-VAL-002 at total', 300, 20, 300, true),
      ('TC-VAL-003 mid', 60, 20, 300, true),
      ('TC-VAL-004 below start', 19, 20, 300, false),
      ('TC-VAL-005 above total', 301, 20, 300, false),
      ('TC-VAL-006 negative', -1, 0, 300, false),
      ('TC-VAL-007 startPage 0 valid', 0, 0, 300, true),
      ('TC-VAL-008 start may equal total', 300, 300, 300, true),
      ('TC-VAL-009 start > total', 301, 301, 300, false),
    ];
    for (final (id, page, startPage, totalPages, expected) in cases) {
      test(id, () {
        final result = ProgressEngine.isValidPage(
          page,
          startPage: startPage,
          totalPages: totalPages,
        );
        expect(result, expected);
      });
    }
  });
}
