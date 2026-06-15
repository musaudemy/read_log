// =============================================================================
// Epic A — single-dispatch + interface-seam GREP guards (ADR-A1/A2 · AC-NF).
// =============================================================================
//
// Mirrors the AC-NF5 single-definition greps (`ac_nf5_grep_test.dart`): the
// `ReaderAction` dispatch lives in exactly ONE place so the volume keys (A1),
// tap zones (A2), and the overlay handle never drift. These read the production
// source and assert:
//
//  * TC-A-GREP-001 — the `switch (action)` over `ReaderAction` (the dispatch
//    table) appears in exactly ONE file, and it is
//    `reader_action_dispatcher.dart`; the `scrollByViewport(` scroll primitive
//    is DEFINED once.
//  * TC-A-GREP-002 — the cubit / page / dispatcher reference the
//    `ReaderControlsStore` INTERFACE only — never the concrete
//    `ReaderControlsStoreImpl` (mirrors the reader-settings-store seam).
//  * OVERRIDE guard — `scrollByViewport` is a CONTIGUOUS scroll: it must NOT set
//    the `_programmaticJump` suppression flag (reading via volume/tap scroll
//    advances confirmed progress through the normal dwell pipeline, like a
//    finger-fling; only TOC/go-to JUMPS keep the guard).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every `.dart` file under [dir] (recursive), excluding generated `*.g.dart`.
List<File> _dartFilesIn(Directory dir) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
    .toList();

String _repo(String relative) => '${Directory.current.path}/$relative';

void main() {
  final libDir = Directory('lib');

  const dispatcherPath =
      'lib/features/reader/presentation/reader_action_dispatcher.dart';

  test(
      'TC-A-GREP-001: exactly ONE ReaderAction dispatch switch in lib/, in '
      'reader_action_dispatcher.dart', () {
    // The dispatch switch is a `switch (action)` whose body references the enum
    // cases (`case ReaderAction.`). Count files that contain BOTH a
    // `switch (action)` and a `case ReaderAction.scrollUp` (a marker case).
    final switchRe = RegExp(r'switch\s*\(\s*action\s*\)');
    final hits = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      final src = file.readAsStringSync();
      if (switchRe.hasMatch(src) &&
          src.contains('case ReaderAction.scrollUp')) {
        hits.add(file.path);
      }
    }
    expect(
      hits.length,
      1,
      reason: 'The ReaderAction dispatch switch must live in exactly one file '
          '(ADR-A1); found in: $hits',
    );
    expect(
      hits.single.replaceAll(r'\', '/'),
      contains('reader_action_dispatcher.dart'),
    );
  });

  test(
      'TC-A-GREP-001b: scrollByViewport is DEFINED once (the scroll primitive)',
      () {
    // The single scroll primitive: count the DEFINITION
    // (`void scrollByViewport(`), not callbacks/usages. It is the view's
    // (`reader_page.dart`) — the dispatcher takes it as an injected callback.
    final defRe = RegExp(r'void\s+scrollByViewport\s*\(');
    final defs = <String>[];
    for (final file in _dartFilesIn(libDir)) {
      if (defRe.hasMatch(file.readAsStringSync())) defs.add(file.path);
    }
    expect(
      defs.length,
      1,
      reason: 'one scrollByViewport definition (no duplicated scroll math); '
          'found: $defs',
    );
    expect(
      defs.single.replaceAll(r'\', '/'),
      contains('features/reader/presentation/pages/reader_page.dart'),
    );
  });

  test(
      'TC-A-GREP-002: cubit / page / dispatcher reference the controls-store '
      'INTERFACE only — never the concrete impl', () {
    final sources = [
      File(_repo('lib/features/reader/presentation/cubit/reader_cubit.dart')),
      File(_repo('lib/features/reader/presentation/pages/reader_page.dart')),
      File(_repo(dispatcherPath)),
    ];
    for (final file in sources) {
      final src = file.readAsStringSync();
      expect(
        src.contains('reader_controls_store_impl.dart'),
        isFalse,
        reason:
            '${file.path} must not import the concrete store impl (ADR-A2).',
      );
      expect(
        RegExp(r'\bReaderControlsStoreImpl\b').hasMatch(src),
        isFalse,
        reason: '${file.path} must not name ReaderControlsStoreImpl.',
      );
    }
  });

  test(
      'OVERRIDE guard: scrollByViewport is a CONTIGUOUS scroll — it does NOT set '
      '_programmaticJump (confirms via the normal dwell model)', () {
    final src =
        File(_repo('lib/features/reader/presentation/pages/reader_page.dart'))
            .readAsStringSync();
    // Isolate the scrollByViewport method body (from its signature to the next
    // method or the class end) and assert it never assigns _programmaticJump.
    final start = src.indexOf('void scrollByViewport(');
    expect(start, isNonNegative, reason: 'scrollByViewport must exist');
    // Extract exactly the method body by brace-matching from the first `{` after
    // the signature to its matching `}` — robust against neighbouring members'
    // doc comments (which legitimately mention _programmaticJump).
    final braceOpen = src.indexOf('{', start);
    var depth = 0;
    var end = braceOpen;
    for (var i = braceOpen; i < src.length; i++) {
      if (src[i] == '{') depth++;
      if (src[i] == '}') {
        depth--;
        if (depth == 0) {
          end = i;
          break;
        }
      }
    }
    final body = src.substring(start, end + 1);
    expect(
      body.contains('_programmaticJump'),
      isFalse,
      reason: 'scrollByViewport must NOT touch the jump-suppression guard — a '
          'volume/tap scroll advances confirmed progress via the dwell pipeline '
          '(the scroll-confirms-via-dwell OVERRIDE).',
    );
  });
}
