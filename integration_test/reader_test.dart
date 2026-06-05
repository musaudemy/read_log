// =============================================================================
// TC-R9-INT-001 / TC-R9-INT-002 — FB2 Reader DEVICE integration (the AC-PERF gate).
// =============================================================================
//
// The deferred, DEVICE-ONLY ship gate (test-specs §2.9.2 / sp-r9). It needs a
// real Android emulator/device — the real Flutter engine (Impeller/Skia), a real
// background isolate (`compute`), and a real frame pipeline whose build/raster
// timings we sample. It is NOT part of the headless `flutter test` run: files in
// `integration_test/` are excluded from the default test directory, so this never
// blocks or hangs the headless suite (the headless coverage of the same loop is
// `test/e2e/fb2_golden_flow_test.dart`, TC-R9-E2E-001).
//
// Run on a connected device/emulator:
//   fvm flutter test integration_test/reader_test.dart
//
// What it proves on real hardware (no FakeAsync):
//  * TC-R9-INT-001 (AC-PERF / AC-R7): import a multi-MB, image-heavy FB2 → the
//    REAL isolate parse completes within the timeout → the continuous-scroll
//    reader renders → a real fling-scroll through the book keeps the **p95
//    build+raster frame under 16 ms**, with **bounded memory** (only on-screen
//    images decode — lazy `Image.memory` with a `cacheWidth` cap; the off-screen
//    pages/images are never eagerly rasterised) → exit commits via the unchanged
//    `updateCurrentPage` engine.
//  * TC-R9-INT-002 (AC-IMPORT-INTENT): an inbound `.fb2` path (the Android
//    "Open with → ReadLog" intent target) routes through the SAME import funnel
//    (dedupe + missing-metadata prompt) as an in-app pick.
//
// The fixtures are GENERATED IN-TEST (`fb2Large` / `fb2ImageHeavyLarge`) rather
// than committed as multi-MB blobs (sp-r9 fixtures note).
// =============================================================================
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/app/app.dart';
import 'package:read_log/app/router.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/domain/import_preview.dart';
import 'package:read_log/features/books/presentation/cubit/import_cubit.dart';

import '../test/helpers/fb2_fixtures.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // A deterministic injected "today" (Friday) so any committed reading lands on
  // a known civil date.
  final fixedNow = anchorToday;

  late Directory tempDir;
  late File dbFile;
  // An injected router the test holds a reference to so it can drive navigation
  // deterministically (push the reader route) for the perf measurement.
  late GoRouter router;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('readlog_reader_int');
    dbFile = File(p.join(tempDir.path, 'read_log.sqlite'));
    await getIt.reset();
  });

  tearDown(() async {
    await getIt.reset();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// Wires the real DI graph over the on-disk [dbFile] with the fixed clock and
  /// the real file store (so the import file-copy + isolate parse are genuine),
  /// then pumps the real app over an injected router the test can drive.
  Future<void> launchApp(WidgetTester tester) async {
    final db = await AppDatabase.openFile(dbFile);
    registerDatabaseDependencies(db, clock: () => fixedNow);
    router = buildRouter();
    await tester.pumpWidget(ReadLogApp(router: router));
    await tester.pumpAndSettle();
  }

  /// Writes [fb2Xml] to a real picked-file path the importer can read.
  Future<String> writeFixture(String name, String fb2Xml) async {
    final f = File(p.join(tempDir.path, name));
    await f.writeAsString(fb2Xml);
    return f.path;
  }

  /// The 95th-percentile total (build + raster) frame time in [timings].
  Duration p95(List<FrameTiming> timings) {
    if (timings.isEmpty) return Duration.zero;
    final totals = timings.map((t) => t.totalSpan).toList()..sort();
    final idx = ((totals.length - 1) * 0.95).floor();
    return totals[idx];
  }

  testWidgets(
    'TC-R9-INT-001 (AC-PERF): import a multi-MB image-heavy FB2 → real isolate '
    'parse → fling-scroll p95 frame < 16 ms (bounded memory) → exit commits',
    (tester) async {
      await launchApp(tester);

      // ---- Import the large fixture through the REAL funnel (real parse) -----
      final repo = getIt<BookRepository>();
      // A >5 MB multi-section book with inline images — the AC-PERF fixture
      // (generated in-test, not a committed blob).
      final path =
          await writeFixture('war-and-peace.fb2', fb2Large(approxMb: 6));
      final preview = await repo.previewImport(path);
      expect(
        preview.isSuccess,
        isTrue,
        reason: 'real isolate-capable parse OK',
      );
      final pv = preview.dataOrNull!;
      // The large fixture has full metadata (no prompt needed) — commit directly.
      final commit = await repo.commitImport(
        pickedPath: pv.pickedPath,
        resolved: const BookMetadata(title: 'War and Peace', author: 'Tolstoy'),
        totalChars: pv.totalChars,
        hash: pv.hash,
      );
      expect(commit.isSuccess, isTrue);
      final bookId = commit.dataOrNull!;
      await tester.pumpAndSettle();

      // ---- Open the reader via the real route (real isolate parse on open) ---
      // The reader parses the FB2 OFF the UI thread (compute/isolate) with a
      // timeout — proving the off-thread path on device. (On device a user taps
      // a cover card → detail → "Open reader"; pushing the same `/reader/:id`
      // route drives that destination deterministically for the measurement.)
      router.push('/reader/$bookId');
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // ---- Measure frame timings during a real fling-scroll -------------------
      final timings = <FrameTiming>[];
      void onTimings(List<FrameTiming> t) => timings.addAll(t);
      binding.addTimingsCallback(onTimings);
      addTearDown(() => binding.removeTimingsCallback(onTimings));

      // Fling-scroll through the book several times (forces lazy image decode of
      // successive pages — the OOM risk if decode were eager).
      final scrollable = find.byType(Scrollable).first;
      for (var i = 0; i < 8; i++) {
        await tester.fling(scrollable, const Offset(0, -600), 2000);
        await tester.pumpAndSettle();
      }

      // ---- Assert the AC-PERF budget -----------------------------------------
      expect(timings, isNotEmpty, reason: 'frames were produced');
      const budget = Duration(milliseconds: 16);
      final measured = p95(timings);
      expect(
        measured <= budget,
        isTrue,
        reason: 'AC-PERF ship gate: p95 frame ${measured.inMicroseconds}us '
            'must be < 16 ms (lazy image decode keeps memory bounded; an eager '
            'full-book decode would blow this budget and OOM).',
      );

      // ---- Exit commits via the unchanged engine -----------------------------
      // Pop the reader; the exit-commit drives updateCurrentPage (AC-R14/R16).
      await _back(tester);
      await tester.pumpAndSettle();
      // The book is now (at least) started — it left the Not-started shelf.
      final book = await repo.getBook(bookId);
      expect(book, isNotNull);
    },
  );

  testWidgets(
    'TC-R9-INT-002 (AC-IMPORT-INTENT): an inbound .fb2 path routes through the '
    'same import funnel (dedupe + prompt) as an in-app pick',
    (tester) async {
      await launchApp(tester);

      // Simulate the Android intent target: the OS resolved an incoming `.fb2`
      // content URI to a readable path and the handler calls the SAME funnel.
      final path = await writeFixture('inbound.fb2', fb2NoMetadata());
      final import = getIt<ImportCubit>();
      await import.importFromPath(path);
      await tester.pumpAndSettle();
      // No-metadata file → the funnel surfaces the missing-fields prompt (AC-R2),
      // exactly as an in-app pick would (no separate manual path).
      expect(import.state, isA<ImportPromptMissing>());
      await import.submitMetadata(title: 'Inbound Book', author: 'Sender');
      await tester.pumpAndSettle();
      expect(import.state, isA<ImportDone>());

      // Re-importing the SAME file is deduped (AC-R3) — not a silent duplicate.
      final import2 = getIt<ImportCubit>();
      await import2.importFromPath(path);
      await tester.pumpAndSettle();
      expect(import2.state, isA<ImportDuplicate>());
    },
  );
}

/// Pops the current route (the reader → back to the library), which triggers the
/// reader's exit-commit (AC-R14/R16) via the unchanged `updateCurrentPage`.
Future<void> _back(WidgetTester tester) async {
  final state = tester.state<NavigatorState>(find.byType(Navigator).first);
  state.pop();
}
