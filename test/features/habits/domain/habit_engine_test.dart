// HabitEngine unit specs (test-specs §3) — the HIGHEST-PRIORITY, ≥90%-coverage
// pure logic. Table-driven, deterministic, no Flutter/Drift, no wall clock.
//
// Covers TC-HENG-ISMET-001..009 (+ property), TC-HENG-BEST-001..009 (+ property).
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/habits/domain/habit.dart';
import 'package:read_log/features/habits/domain/habit_engine.dart';

void main() {
  group('HabitEngine.isMet — THE single "met" rule', () {
    // (type, target, dayTotal) → expected
    const cases = <(String, HabitType, int?, int, bool)>[
      ('TC-HENG-ISMET-001', HabitType.yesno, null, 1, true),
      ('TC-HENG-ISMET-002', HabitType.yesno, null, 0, false),
      ('TC-HENG-ISMET-003', HabitType.yesno, null, 137, true),
      ('TC-HENG-ISMET-004', HabitType.count, 50, 50, true),
      ('TC-HENG-ISMET-005', HabitType.count, 50, 49, false),
      ('TC-HENG-ISMET-006', HabitType.count, 50, 51, true),
      ('TC-HENG-ISMET-007', HabitType.count, 50, 0, false),
      ('TC-HENG-ISMET-008', HabitType.count, 1, 1, true),
      ('TC-HENG-ISMET-009', HabitType.count, 1, 0, false),
    ];

    for (final (id, type, target, dayTotal, expected) in cases) {
      test('$id ($type, target=$target, dayTotal=$dayTotal) → $expected', () {
        expect(HabitEngine.isMet(type, target, dayTotal), expected);
      });
    }

    test('TC-HENG-ISMET-PROP-001 count: isMet == (D >= T) over many cases', () {
      final rng = math.Random(20260615);
      for (var i = 0; i < 300; i++) {
        final target = 1 + rng.nextInt(500); // [1, 500]
        final dayTotal = rng.nextInt(1001); // [0, 1000]
        expect(
          HabitEngine.isMet(HabitType.count, target, dayTotal),
          dayTotal >= target,
          reason: 'count target=$target dayTotal=$dayTotal',
        );
      }
    });

    test('yes/no ignores target entirely (positive total → met)', () {
      // A defensive (non-canonical) call: yes/no with a stray target still keys
      // off "> 0" only — proving the target is irrelevant for yes/no.
      expect(HabitEngine.isMet(HabitType.yesno, 999, 1), isTrue);
      expect(HabitEngine.isMet(HabitType.yesno, 999, 0), isFalse);
    });

    test('count with a null target is a programming error → throws', () {
      // Validation guarantees a count habit has a target; reaching here with
      // null is a bug, not "always met". Documented precondition.
      expect(
        () => HabitEngine.isMet(HabitType.count, null, 10),
        throwsA(isA<Error>()),
      );
    });
  });

  group('HabitEngine.bestStreak — longest consecutive met-day run (pure)', () {
    DateTime d(int month, int day) => DateTime(2026, month, day);

    test('TC-HENG-BEST-001 empty → 0', () {
      expect(HabitEngine.bestStreak(const <DateTime>[]), 0);
    });

    test('TC-HENG-BEST-002 single day → 1', () {
      expect(HabitEngine.bestStreak([d(6, 10)]), 1);
    });

    test('TC-HENG-BEST-003 all consecutive → 3', () {
      expect(HabitEngine.bestStreak([d(6, 10), d(6, 11), d(6, 12)]), 3);
    });

    test('TC-HENG-BEST-004 two runs (2 & 3) → 3 (longest)', () {
      final dates = [d(6, 8), d(6, 9), d(6, 12), d(6, 13), d(6, 14)];
      expect(HabitEngine.bestStreak(dates), 3);
    });

    test('TC-HENG-BEST-005 all gaps → 1', () {
      expect(HabitEngine.bestStreak([d(6, 10), d(6, 12), d(6, 14)]), 1);
    });

    test('TC-HENG-BEST-006 unsorted → 3 (order-independent)', () {
      expect(HabitEngine.bestStreak([d(6, 12), d(6, 10), d(6, 11)]), 3);
    });

    test('TC-HENG-BEST-007 duplicate day collapses → 2', () {
      expect(HabitEngine.bestStreak([d(6, 10), d(6, 10), d(6, 11)]), 2);
    });

    test('TC-HENG-BEST-008 run across month boundary → 3', () {
      expect(HabitEngine.bestStreak([d(5, 30), d(5, 31), d(6, 1)]), 3);
    });

    test('TC-HENG-BEST-009 run across a DST week (Mon..Sun) → 7', () {
      // 2026-03-08 is US spring-forward; civil-day adjacency must hold.
      final week = [
        DateTime(2026, 3, 8),
        DateTime(2026, 3, 9),
        DateTime(2026, 3, 10),
        DateTime(2026, 3, 11),
        DateTime(2026, 3, 12),
        DateTime(2026, 3, 13),
        DateTime(2026, 3, 14),
      ];
      expect(HabitEngine.bestStreak(week), 7);
    });

    test('bestStreak ignores time-of-day (same civil day collapses)', () {
      expect(
        HabitEngine.bestStreak([
          DateTime(2026, 6, 10, 8),
          DateTime(2026, 6, 10, 23, 59),
          DateTime(2026, 6, 11, 0, 1),
        ]),
        2,
      );
    });

    test('TC-HENG-BEST-PROP-001 clean run of length k → k; embedded → ≥ k', () {
      final rng = math.Random(424242);
      for (var i = 0; i < 50; i++) {
        final k = 1 + rng.nextInt(10);
        // A clean consecutive run of length k starting at a random base day.
        final base = DateTime(2026, 1, 1).add(Duration(days: rng.nextInt(300)));
        final run = [for (var j = 0; j < k; j++) base.add(Duration(days: j))];
        expect(HabitEngine.bestStreak(run), k, reason: 'clean run k=$k');

        // Same run embedded in distant noise → still ≥ k (and == k here, since
        // the noise is isolated singletons far away).
        final noise = [
          base.add(const Duration(days: 100)),
          base.add(const Duration(days: 200)),
        ];
        final embedded = [...noise, ...run];
        expect(HabitEngine.bestStreak(embedded), greaterThanOrEqualTo(k));
      }
    });
  });
}
