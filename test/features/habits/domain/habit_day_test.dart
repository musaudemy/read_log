// HabitDay value-object specs (test-specs §5.1 / ACH-14 tri-state support).
//
// HabitDay carries the grid cell's `met` boolean plus an `isToday` flag so the
// UI can render the today-cell tri-state: met=✓, today-not-yet-met=neutral,
// past-miss=✗. Equatable so identical grids compare equal (suppresses rebuilds).
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';

void main() {
  final day = DateTime(2026, 6, 13);

  test('defaults: isToday is false', () {
    final cell = HabitDay(day, met: true);
    expect(cell.date, day);
    expect(cell.met, isTrue);
    expect(cell.isToday, isFalse);
  });

  test('Equatable: same date+met+isToday compare equal', () {
    expect(HabitDay(day, met: false), HabitDay(day, met: false));
    expect(
      HabitDay(day, met: true, isToday: true),
      HabitDay(day, met: true, isToday: true),
    );
  });

  test('Equatable: differing met / isToday / date are not equal', () {
    expect(HabitDay(day, met: true), isNot(HabitDay(day, met: false)));
    expect(
      HabitDay(day, met: false, isToday: true),
      isNot(HabitDay(day, met: false)),
    );
    expect(
      HabitDay(day, met: false),
      isNot(HabitDay(DateTime(2026, 6, 14), met: false)),
    );
  });

  test('today-not-yet-met is neutral: met=false + isToday=true', () {
    // The tri-state contract — a past miss (isToday=false, met=false) and a
    // today-not-yet cell (isToday=true, met=false) are distinguishable.
    final pastMiss = HabitDay(day, met: false);
    final todayNotYet = HabitDay(day, met: false, isToday: true);
    expect(pastMiss, isNot(todayNotYet));
    expect(todayNotYet.met, isFalse);
    expect(todayNotYet.isToday, isTrue);
  });
}
