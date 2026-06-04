// Anti-duplication + purity static checks (test-specs §3.3, ACH-NF2).
//
// These read the production source and assert structural invariants:
//  * `isMet` is defined EXACTLY once in lib/ (the single "met" rule).
//  * `HabitEngine` does NOT redefine `currentStreak` (only ProgressEngine does);
//    callers reuse `ProgressEngine.currentStreak`.
//  * `max(0,` still appears exactly once in lib/ (the original day-delta clamp).
//  * `habit_engine.dart` / `habit_day.dart` import no Flutter/Drift.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Recursively collect every `.dart` file under [dir].
List<File> _dartFilesIn(Directory dir) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .toList();

void main() {
  final libDir = Directory('lib');

  test('TC-HENG-GREP-001a `isMet` is defined exactly once in lib/', () {
    // Count *definitions* of isMet (a method signature returning bool), not
    // doc-comment mentions. The single definition lives in HabitEngine.
    final defRe = RegExp(r'\bbool\s+isMet\s*\(');
    var count = 0;
    for (final file in _dartFilesIn(libDir)) {
      count += defRe.allMatches(file.readAsStringSync()).length;
    }
    expect(count, 1, reason: 'isMet must be the single source of "met".');
  });

  test('TC-HENG-GREP-001b HabitEngine does not redefine currentStreak', () {
    // No `currentStreak` *definition* anywhere under features/habits/. Calls to
    // ProgressEngine.currentStreak are allowed (and expected) in the repo.
    final habitsDir = Directory('lib/features/habits');
    final defRe = RegExp(r'\bint\s+currentStreak\s*\(');
    for (final file in _dartFilesIn(habitsDir)) {
      final matches = defRe.allMatches(file.readAsStringSync());
      expect(
        matches,
        isEmpty,
        reason: '${file.path} must not define currentStreak (reuse '
            'ProgressEngine.currentStreak).',
      );
    }
  });

  test('TC-HENG-GREP-001c `max(0,` appears exactly once in lib/', () {
    final clampRe = RegExp(r'max\(0,');
    var count = 0;
    for (final file in _dartFilesIn(libDir)) {
      count += clampRe.allMatches(file.readAsStringSync()).length;
    }
    expect(
      count,
      1,
      reason: 'The non-negative day-delta clamp lives only in ProgressEngine.',
    );
  });

  test('TC-HENG-PURITY-001 engine + HabitDay import no Flutter/Drift', () {
    final pureFiles = [
      File('lib/features/habits/domain/habit_engine.dart'),
      File('lib/features/habits/domain/habit_day.dart'),
    ];
    final bannedImport = RegExp(
      r'''import\s+['"]package:(flutter|drift)/''',
    );
    for (final file in pureFiles) {
      expect(file.existsSync(), isTrue, reason: '${file.path} should exist');
      final src = file.readAsStringSync();
      expect(
        bannedImport.hasMatch(src),
        isFalse,
        reason: '${file.path} must stay framework-free (pure Dart).',
      );
    }
  });
}
