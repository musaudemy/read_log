// =============================================================================
// AC-G3 / AC-NF single-`isMet` + purity GREP gate (TC-G-GREP-001a..e).
// =============================================================================
//
// The relocated home of the old `habit_engine_grep_test.dart`'s `isMet` gate
// (Habits is removed). Reads the production `lib/` source like
// `ac_nf5_grep_test.dart` and asserts:
//
//  * TC-G-GREP-001a — exactly ONE `bool isMet(` definition in lib/.
//  * TC-G-GREP-001b — it lives in `statistics/domain/goal_engine.dart`.
//  * TC-G-GREP-001c — no `HabitEngine` token survives; `lib/features/habits`
//    does not exist (cross-check with TC-G-NAV-001).
//  * TC-G-GREP-001d — `goal_engine.dart` imports no Flutter/Drift (pure Dart).
//  * TC-G-GREP-001e — no `DateTime.now()` inside `goal_engine.dart`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every `.dart` file under [dir] (recursive), excluding generated `*.g.dart`.
List<File> _dartFilesIn(Directory dir) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

void main() {
  final libDir = Directory('lib');

  test('TC-G-GREP-001a: exactly ONE `isMet` definition in lib/', () {
    final defRe = RegExp(r'\bbool\s+isMet\s*\(');
    final hits = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (defRe.allMatches(file.readAsStringSync()).isNotEmpty) {
        hits.add(file.path);
      }
    }
    expect(
      hits.length,
      1,
      reason: '"met" is defined exactly once (GoalEngine.isMet); found: $hits',
    );
  });

  test('TC-G-GREP-001b: the one `isMet` lives in goal_engine.dart', () {
    final defRe = RegExp(r'\bbool\s+isMet\s*\(');
    final hits = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (defRe.allMatches(file.readAsStringSync()).isNotEmpty) {
        hits.add(file.path);
      }
    }
    expect(hits, hasLength(1));
    expect(
      hits.single.replaceAll(r'\', '/'),
      contains('features/statistics/domain/goal_engine.dart'),
    );
  });

  test('TC-G-GREP-001c: HabitEngine is gone; lib/features/habits absent', () {
    final offenders = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (file.readAsStringSync().contains('HabitEngine')) {
        offenders.add(file.path);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'no HabitEngine references must remain; found: $offenders',
    );
    expect(
      Directory('lib/features/habits').existsSync(),
      isFalse,
      reason: 'the habits feature dir is removed',
    );
  });

  test('TC-G-GREP-001d: goal_engine.dart imports no Flutter/Drift', () {
    final src = File('lib/features/statistics/domain/goal_engine.dart')
        .readAsStringSync();
    final banned = RegExp(r'''import\s+['"]package:(flutter|drift)/''');
    expect(
      banned.hasMatch(src),
      isFalse,
      reason: 'goal_engine.dart must stay framework-free (pure Dart).',
    );
  });

  test('TC-G-GREP-001e: no DateTime.now() inside goal_engine.dart', () {
    final src = File('lib/features/statistics/domain/goal_engine.dart')
        .readAsStringSync();
    expect(
      src.contains('DateTime.now()'),
      isFalse,
      reason: 'the engine is pure + clock-free.',
    );
  });
}
