// Epic C grep / single-source gates (AC-NF · ADR-C3) — the C-S1 subset.
//
// Reads the production source (like `ac_nf5_grep_test.dart`) and asserts the
// structural invariants the data spine must hold:
//
//  * TC-C-GREP-002 — the domain bookmark type is `UserBookmark`, never a
//    hand-written `Bookmark` (which would conflate with `Books.bookmarkOffset`).
//  * TC-C-GREP-003 — the cubit + reader page reference the `BookmarksRepository`
//    INTERFACE only, never the concrete impl (the third interface seam).
//
//  * TC-C-GREP-001 — the placeholder-aware offset translator
//    `modelOffsetForContentOffset` AND the C-S3 highlight-render helper
//    `applyHighlights` are each defined in EXACTLY ONE file, beside `inlineSpan`
//    (`reader_node_view.dart`) — render + capture share one span model, so they
//    can never drift (the C-CRIT-1 failure mode).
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
  test(
      'TC-C-GREP-002: the domain type is UserBookmark, never a hand-written '
      'Bookmark', () {
    // Scan every reader .dart file (excluding generated Drift names). A
    // hand-written domain class `Bookmark` is forbidden — only `UserBookmark`
    // (the value object) and the Drift-generated `BookmarkRow`/`BookmarksCompanion`
    // names are allowed (the latter live in *.g.dart, already excluded).
    final readerDir = Directory(_repo('lib/features/reader'));
    final classDeclRe = RegExp(r'\bclass\s+Bookmark\b');
    final offenders = <String>[];
    var sawUserBookmark = false;
    for (final file in _dartFilesIn(readerDir)) {
      final src = file.readAsStringSync();
      if (classDeclRe.hasMatch(src)) offenders.add(file.path);
      if (src.contains('class UserBookmark')) sawUserBookmark = true;
    }
    expect(
      offenders,
      isEmpty,
      reason: 'No hand-written domain class `Bookmark` (ADR-C3 — it would '
          'conflate with Books.bookmarkOffset). Use `UserBookmark`. Found: '
          '$offenders',
    );
    expect(
      sawUserBookmark,
      isTrue,
      reason: 'The domain bookmark value type `UserBookmark` must exist.',
    );

    // The domain value object file is named user_bookmark.dart, not
    // bookmark.dart (belt-and-braces against the conflation).
    expect(
      File(_repo('lib/features/reader/domain/user_bookmark.dart')).existsSync(),
      isTrue,
    );
    expect(
      File(_repo('lib/features/reader/domain/bookmark.dart')).existsSync(),
      isFalse,
      reason: 'No domain `bookmark.dart` — the resume offset stays distinct.',
    );
  });

  test(
      'TC-C-GREP-003: the cubit + reader page reference the BookmarksRepository '
      'INTERFACE only (never the impl)', () {
    final cubit =
        File(_repo('lib/features/reader/presentation/cubit/reader_cubit.dart'))
            .readAsStringSync();
    final page = File(
      _repo('lib/features/reader/presentation/pages/reader_page.dart'),
    ).readAsStringSync();

    for (final entry
        in {'reader_cubit.dart': cubit, 'reader_page.dart': page}.entries) {
      expect(
        entry.value.contains('bookmarks_repository_impl.dart'),
        isFalse,
        reason: '${entry.key} must not import the concrete '
            'bookmarks_repository_impl.dart (interface seam — ADR-C3).',
      );
      expect(
        RegExp(r'\bBookmarksRepositoryImpl\b').hasMatch(entry.value),
        isFalse,
        reason: '${entry.key} must not name the concrete '
            'BookmarksRepositoryImpl.',
      );
    }

    // The cubit DOES depend on the interface (the seam is real).
    expect(cubit.contains('BookmarksRepository '), isTrue);
    expect(cubit.contains('bookmarks_repository.dart'), isTrue);
  });

  test(
      'TC-C-GREP-001: exactly ONE file defines modelOffsetForContentOffset, and '
      'it is reader_node_view.dart (beside inlineSpan)', () {
    // The DEFINITION (a top-level `int modelOffsetForContentOffset(`), not a
    // call site. A duplicated translator would let capture + render drift —
    // the C-CRIT-1 failure mode.
    final defRe = RegExp(r'\bint\s+modelOffsetForContentOffset\s*\(');
    final definers = <String>[];
    for (final file in _dartFilesIn(Directory(_repo('lib')))) {
      if (defRe.hasMatch(file.readAsStringSync())) definers.add(file.path);
    }
    expect(
      definers.length,
      1,
      reason: 'modelOffsetForContentOffset must be defined in exactly one file '
          '(found: $definers).',
    );
    expect(
      definers.single.replaceAll(r'\', '/'),
      endsWith(
        'lib/features/reader/presentation/widgets/reader_node_view.dart',
      ),
      reason: 'the translator lives beside inlineSpan (render + capture share '
          'one span model — C-CRIT-1 / TC-C-MAP-008).',
    );
  });

  test(
      'TC-C-GREP-001 (C-S3 half): exactly ONE file defines applyHighlights, and '
      'it is reader_node_view.dart (beside inlineSpan)', () {
    // The C-S3 highlight render helper must live beside `inlineSpan` /
    // `modelOffsetForContentOffset` so the run-split (render) and the
    // content→model offset walk (capture) share ONE span model and can never
    // drift. A second copy of the run-split in reader_page.dart / the tracker /
    // the cubit would re-introduce that drift risk.
    final defRe = RegExp(r'\bInlineSpan\s+applyHighlights\s*\(');
    final definers = <String>[];
    for (final file in _dartFilesIn(Directory(_repo('lib')))) {
      if (defRe.hasMatch(file.readAsStringSync())) definers.add(file.path);
    }
    expect(
      definers.length,
      1,
      reason: 'applyHighlights must be defined in exactly one file '
          '(found: $definers).',
    );
    expect(
      definers.single.replaceAll(r'\', '/'),
      endsWith(
        'lib/features/reader/presentation/widgets/reader_node_view.dart',
      ),
      reason: 'the highlight render helper lives beside inlineSpan '
          '(render + capture share one span model — TC-C-GREP-001 / TC-C-HL-009).',
    );
  });
}
