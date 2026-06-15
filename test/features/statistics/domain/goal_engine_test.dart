// GoalEngine specs (TC-G-ENGINE-001a..e). The single, pure "goal met" rule
// `isMet(targetPages, dayTotal) => dayTotal >= targetPages` — it replaces the
// deleted HabitEngine.isMet's count branch. No HabitType, no nullable target,
// no DateTime.now().
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/statistics/domain/goal_engine.dart';

void main() {
  group('GoalEngine.isMet (AC-G3)', () {
    test('TC-G-ENGINE-001a met when dayTotal >= target (table-driven)', () {
      const cases = [
        (50, 50, true),
        (50, 51, true),
        (50, 137, true),
        (1, 1, true),
        (1, 2, true),
      ];
      for (final (target, dayTotal, expected) in cases) {
        expect(
          GoalEngine.isMet(target, dayTotal),
          expected,
          reason: 'isMet($target, $dayTotal)',
        );
      }
    });

    test('TC-G-ENGINE-001b not met when dayTotal < target', () {
      const cases = [
        (50, 49),
        (50, 0),
        (1, 0),
        (100, 99),
      ];
      for (final (target, dayTotal) in cases) {
        expect(
          GoalEngine.isMet(target, dayTotal),
          isFalse,
          reason: 'isMet($target, $dayTotal)',
        );
      }
    });

    test('TC-G-ENGINE-001c boundary equality: dayTotal == target is met', () {
      // The rule is `>=`, not `>`.
      expect(GoalEngine.isMet(50, 50), isTrue);
      expect(GoalEngine.isMet(1, 1), isTrue);
    });

    test('TC-G-ENGINE-001d property: isMet == (dayTotal >= target)', () {
      final rng = Random(20260615);
      for (var i = 0; i < 300; i++) {
        final target = 1 + rng.nextInt(500); // [1, 500]
        final dayTotal = rng.nextInt(1001); // [0, 1000]
        expect(
          GoalEngine.isMet(target, dayTotal),
          dayTotal >= target,
          reason: 'target=$target dayTotal=$dayTotal',
        );
      }
    });

    test('TC-G-ENGINE-001e zero target degenerate guard (pure arithmetic)', () {
      // Validation forbids `< 1` at the repo/form layer (TC-G-REPO-003), so 0
      // never reaches the engine in production. This pins the pure arithmetic:
      // `0 >= 0 == true`, `5 >= 0 == true`.
      expect(GoalEngine.isMet(0, 0), isTrue);
      expect(GoalEngine.isMet(0, 5), isTrue);
    });
  });
}
