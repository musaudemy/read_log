// =============================================================================
// AC-NF5 / AC-NF1 single-source-of-truth + purity GREP guards (sp-r9 §2.9.4).
// =============================================================================
//
// TC-R9-GREP-001..005 — the structural invariants that keep the money-path math
// in ONE home and the pure cores framework-free, now that the FB2 reader (r7)
// added a second derivation (`ProgressEngine.recomputeBook`). These read the
// production source and assert:
//
//  * TC-R9-GREP-001 — exactly ONE `max(0,` day-delta clamp in lib/, in
//    `ProgressEngine.pagesReadForDay` (the original AC-NF5 invariant, preserved).
//  * TC-R9-GREP-002 — exactly ONE per-book recompute WALK (`recomputeBook`
//    *definition*) in `ProgressEngine`; the v3 backup import CALLS it (no second
//    copy of the walk) — C6 / L9.
//  * TC-R9-GREP-003 — no manual book/page write surface (delegated to the
//    dedicated `no_manual_surface_test.dart`; cross-checked here at the interface).
//  * TC-R9-GREP-004 — no Drift/transport types in any `domain/` or pure-`core/`
//    interface (cubits depend on interfaces only).
//  * TC-R9-GREP-005 — `fb2_parser.dart`, `synthetic_pages.dart`,
//    `reading_tracker.dart` import no Flutter / Drift (pure, deterministic).
//
// These are the sp-r9 *consolidation* of the AC-NF5 guard; the per-feature greps
// (`habit_engine_grep_test.dart`, `no_manual_surface_test.dart`,
// `recompute_book_test.dart` TC-R7-RECMP-005) stay as their owning subplans'
// guards — this file is the epic-level ship gate the QA report cites.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every `.dart` file under [dir] (recursive), excluding generated `*.g.dart`.
List<File> _dartFilesIn(Directory dir) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

/// A repo-relative path (the suite runs with the repo root as cwd).
String _repo(String relative) => '${Directory.current.path}/$relative';

void main() {
  final libDir = Directory('lib');

  test('TC-R9-GREP-001: exactly ONE `max(0,` day-delta clamp in lib/', () {
    final clampRe = RegExp(r'max\(0,');
    final hits = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (clampRe.allMatches(file.readAsStringSync()).isNotEmpty) {
        hits.add(file.path);
      }
    }
    expect(
      hits.length,
      1,
      reason: 'The non-negative day-delta clamp lives ONLY in '
          'ProgressEngine.pagesReadForDay; found in: $hits',
    );
    expect(
      hits.single.replaceAll(r'\', '/'),
      contains('core/progress/progress_engine.dart'),
    );
  });

  test(
      'TC-R9-GREP-002: exactly ONE recomputeBook WALK definition (in '
      'ProgressEngine); the v3 backup import calls it, no second copy', () {
    // Count DEFINITIONS (the `static RecomputedBook recomputeBook(` signature),
    // not doc-mentions or calls.
    final defRe = RegExp(r'static\s+RecomputedBook\s+recomputeBook\s*\(');
    final defs = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (defRe.allMatches(file.readAsStringSync()).isNotEmpty) {
        defs.add(file.path);
      }
    }
    expect(
      defs.length,
      1,
      reason:
          'recomputeBook must be defined exactly once (C6/L9); found: $defs',
    );
    expect(
      defs.single.replaceAll(r'\', '/'),
      contains('core/progress/progress_engine.dart'),
    );

    // The backup service must CALL the engine's recompute — it must NOT carry a
    // private re-implementation of the per-entry walk. Cross-check: the call is
    // present and there is no second `pagesReadForDay`-equivalent loop here.
    final backup = File(_repo('lib/features/backup/data/backup_service.dart'))
        .readAsStringSync();
    expect(
      backup.contains('ProgressEngine.recomputeBook'),
      isTrue,
      reason: 'backup v3 import recomputes via the single engine home (C6).',
    );
    // No private clamp / walk leaked into the service (it must not redefine the
    // day-delta math — AC-NF5).
    expect(
      RegExp(r'max\(0,').hasMatch(backup),
      isFalse,
      reason: 'backup_service must not re-implement the clamp.',
    );
  });

  test(
      'TC-R9-GREP-002b: pagesReadForDay is defined exactly once (in '
      'ProgressEngine) — the single clamp home', () {
    final defRe = RegExp(r'static\s+int\s+pagesReadForDay\s*\(');
    final defs = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (defRe.allMatches(file.readAsStringSync()).isNotEmpty) {
        defs.add(file.path);
      }
    }
    expect(defs.length, 1, reason: 'one pagesReadForDay definition; got $defs');
    expect(
      defs.single.replaceAll(r'\', '/'),
      contains('core/progress/progress_engine.dart'),
    );
  });

  test(
      'TC-R9-GREP-003: no manual book/page write surface on the frozen '
      'interface (insertBookWithId excluded as import-only — C8)', () {
    final iface = File(
      _repo('lib/features/books/domain/book_repository.dart'),
    ).readAsStringSync();
    // The manual create/edit surface is gone (AC-R6); only import + reset +
    // the reader-driven update survive.
    expect(
      RegExp(r'\baddBook\s*\(').hasMatch(iface),
      isFalse,
      reason: 'addBook removed (AC-R6)',
    );
    expect(
      RegExp(r'\bResult<void>>\s+updateBook\b').hasMatch(iface),
      isFalse,
      reason: 'updateBook removed (AC-R6)',
    );
    expect(iface.contains('previewImport'), isTrue);
    expect(iface.contains('commitImport'), isTrue);
    expect(iface.contains('resetReadingProgress'), isTrue);
    expect(iface.contains('updateCurrentPage'), isTrue);

    // The router declares no manual create/edit route.
    final router = File(_repo('lib/app/router.dart')).readAsStringSync();
    expect(router.contains("'/book/new'"), isFalse);
    expect(router.contains("'/book/:id/edit'"), isFalse);
  });

  test('TC-R9-GREP-004: domain + repository interfaces import no Drift', () {
    final domainDirs = [
      Directory(_repo('lib/features/books/domain')),
      Directory(_repo('lib/features/statistics/domain')),
      Directory(_repo('lib/features/habits/domain')),
      Directory(_repo('lib/features/reader/domain')),
    ];
    final offenders = <String>[];
    for (final dir in domainDirs) {
      if (!dir.existsSync()) continue;
      for (final file in _dartFilesIn(dir)) {
        if (file.readAsStringSync().contains('package:drift/')) {
          offenders.add(file.path);
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'domain layers must stay Drift-free; offenders: $offenders',
    );
  });

  test('TC-R9-GREP-005: parser / synthetic-pages / reading-tracker are pure',
      () {
    final pureFiles = [
      File(_repo('lib/core/fb2/fb2_parser.dart')),
      File(_repo('lib/core/fb2/synthetic_pages.dart')),
      File(_repo('lib/core/reader/reading_tracker.dart')),
      // The progress + synthetic-page math homes too (defence in depth).
      File(_repo('lib/core/progress/progress_engine.dart')),
    ];
    final banned = RegExp(r'''import\s+['"]package:(flutter|drift)/''');
    for (final file in pureFiles) {
      expect(file.existsSync(), isTrue, reason: '${file.path} should exist');
      expect(
        banned.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: '${file.path} must stay framework-free (pure Dart).',
      );
    }
  });
}
