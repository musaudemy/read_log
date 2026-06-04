// Habit entity + HabitType mapping specs (test-specs §3.4 / TC-HENG-MAP-*).
// The single HabitType.fromStorage/toStorage mapping (Eng Q-4) and the shape
// validation helper. Pure — no Drift/Flutter.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/habits/domain/habit.dart';

void main() {
  group('HabitType storage mapping (single source — Q-4)', () {
    test('TC-HENG-MAP-001 fromStorage("yesno")', () {
      expect(HabitType.fromStorage('yesno'), HabitType.yesno);
    });

    test('TC-HENG-MAP-002 fromStorage("count")', () {
      expect(HabitType.fromStorage('count'), HabitType.count);
    });

    test('TC-HENG-MAP-003 toStorage tokens', () {
      expect(HabitType.yesno.toStorage(), 'yesno');
      expect(HabitType.count.toStorage(), 'count');
    });

    test('TC-HENG-MAP-004 round-trip identity', () {
      for (final t in HabitType.values) {
        expect(HabitType.fromStorage(t.toStorage()), t);
      }
    });

    test('TC-HENG-MAP-005 unknown token throws FormatException', () {
      expect(
        () => HabitType.fromStorage('weekly'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Habit.isValidShape (count => target >= 1)', () {
    test('yes/no valid only with a null target', () {
      expect(Habit.isValidShape(HabitType.yesno, null), isTrue);
      expect(Habit.isValidShape(HabitType.yesno, 5), isFalse);
    });

    test('count valid only with target >= 1', () {
      expect(Habit.isValidShape(HabitType.count, null), isFalse);
      expect(Habit.isValidShape(HabitType.count, 0), isFalse);
      expect(Habit.isValidShape(HabitType.count, -3), isFalse);
      expect(Habit.isValidShape(HabitType.count, 1), isTrue);
      expect(Habit.isValidShape(HabitType.count, 50), isTrue);
    });

    test('entity isValid / isCount / isArchived getters', () {
      final yes = Habit(
        id: 1,
        name: 'Read every day',
        type: HabitType.yesno,
        createdAt: DateTime.utc(2026, 6, 1),
      );
      expect(yes.isValid, isTrue);
      expect(yes.isCount, isFalse);
      expect(yes.isArchived, isFalse);

      final count = Habit(
        id: 2,
        name: 'Read 50 a day',
        type: HabitType.count,
        targetPages: 50,
        createdAt: DateTime.utc(2026, 6, 1),
        archivedAt: DateTime.utc(2026, 6, 10),
      );
      expect(count.isValid, isTrue);
      expect(count.isCount, isTrue);
      expect(count.isArchived, isTrue);
    });
  });
}
