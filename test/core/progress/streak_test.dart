// Streak pure-function specs (SP-04, test-specs §3.8).
// Semantic decision (readlog-mvp Resolved Q1): streak = consecutive run ending
// "today if logged, else yesterday". Not logging yet today does NOT break it;
// it breaks only after a full empty day. Clock injected via `today`.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/progress/progress_engine.dart';

void main() {
  // Anchor today = Monday 2026-06-01 (test-specs §1.3).
  DateTime d(int y, int m, int day) => DateTime(y, m, day);
  final today = d(2026, 6, 1);

  test('TC-STREAK-001 {05-30,05-31,06-01} -> 3 (today + 2 prior)', () {
    final dates = [d(2026, 5, 30), d(2026, 5, 31), d(2026, 6, 1)];
    expect(ProgressEngine.currentStreak(dates, today: today), 3);
  });

  test('TC-STREAK-002 {05-30,06-01} gap on 05-31 -> 1 (only today)', () {
    final dates = [d(2026, 5, 30), d(2026, 6, 1)];
    expect(ProgressEngine.currentStreak(dates, today: today), 1);
  });

  test('TC-STREAK-003 {05-30,05-31} today NOT logged -> 2 (run ending yday)',
      () {
    final dates = [d(2026, 5, 30), d(2026, 5, 31)];
    expect(ProgressEngine.currentStreak(dates, today: today), 2);
  });

  test('TC-STREAK-004 {} no entries ever -> 0', () {
    expect(ProgressEngine.currentStreak(const <DateTime>[], today: today), 0);
  });

  test('TC-STREAK-005 {06-01} only -> 1', () {
    expect(ProgressEngine.currentStreak([d(2026, 6, 1)], today: today), 1);
  });

  test('TC-STREAK-006 {05-25..05-31} 7-run, today unlogged -> 7', () {
    final dates = [
      for (var day = 25; day <= 31; day++) d(2026, 5, day),
    ];
    expect(ProgressEngine.currentStreak(dates, today: today), 7);
  });

  test('TC-STREAK-007 {04-01,05-30,05-31,06-01} -> 3 (ignores old isolate)',
      () {
    final dates = [
      d(2026, 4, 1),
      d(2026, 5, 30),
      d(2026, 5, 31),
      d(2026, 6, 1),
    ];
    expect(ProgressEngine.currentStreak(dates, today: today), 3);
  });

  test('today unlogged AND yesterday unlogged -> 0 (broken after full day)',
      () {
    // Most recent entry is 05-30, today is 06-01 -> yesterday (05-31) empty.
    final dates = [d(2026, 5, 29), d(2026, 5, 30)];
    expect(ProgressEngine.currentStreak(dates, today: today), 0);
  });

  test('robust to unsorted + duplicate input dates (with intraday times)', () {
    final dates = [
      DateTime(2026, 6, 1, 9), // today, with a time component
      d(2026, 5, 31),
      DateTime(2026, 5, 31, 23, 59), // duplicate civil date, later time
      d(2026, 5, 30),
    ];
    expect(ProgressEngine.currentStreak(dates, today: today), 3);
  });

  test('TC-STREAK-PROP-001 consecutive run of length k ending today -> k', () {
    final rng = Random(13);
    for (var trial = 0; trial < 100; trial++) {
      final k = rng.nextInt(60) + 1; // [1,60]
      final base = DateTime(2026, 6, 1);
      final dates = [
        for (var i = 0; i < k; i++)
          DateTime(base.year, base.month, base.day - i),
      ];
      expect(
        ProgressEngine.currentStreak(dates, today: base),
        k,
        reason: 'k=$k',
      );
    }
  });
}
