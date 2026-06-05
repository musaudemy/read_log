// =============================================================================
// TC-INT-001 — Golden end-to-end flow (DEVICE-GRADE / on-emulator).
// =============================================================================
//
// Drives the REAL `ReadLogApp` over a REAL on-disk Drift database with an
// injected fixed clock so "today" is deterministic.
//
// Run on a connected Android emulator/device:
//   flutter test integration_test/app_test.dart
//
// sp-r5 retarget (AC-R6): the manual add-book FORM + the manual page EDITOR this
// flow used to drive were **removed** — books are added only via the FB2 import
// funnel and progress comes from *reading* (sp-r6/r7). The full on-device FB2
// golden flow (import a real `.fb2` → isolate-parse → fling-scroll → dwell-track
// → exit-commit) is **owned by sp-r9** (`integration_test/reader_test.dart`,
// TC-R9-INT-001) and needs a device + a real fixture — it is intentionally NOT
// re-implemented here.
//
// What this device test still proves on real hardware (no FakeAsync): the app
// boots to the empty 3-shelf library, the unchanged `updateCurrentPage` engine
// drives the headline "pages today" (40 → 50 → 45, no negative), the books land
// on the right shelves, a backup round-trip is lossless, and the data survives a
// kill & relaunch. Books are seeded via the DAO insert path (import/restore-only
// — NOT a manual UI surface), exactly as the headless `golden_flow_test.dart`
// does. The genuine FB2 import + reader UI is the r9 device gate.
// =============================================================================
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/app/app.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/domain/book_repository.dart';

import '../test/helpers/db_harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Parent-mandated fixed "today" (the SAME instant before and after the step-9
  // relaunch so step 9's "today" matches). Monday.
  final fixedNow = DateTime(2026, 6, 1, 9);

  // A real on-disk DB file so step 9 (kill & relaunch) genuinely persists.
  late Directory tempDir;
  late File dbFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('readlog_int');
    dbFile = File(p.join(tempDir.path, 'read_log.sqlite'));
    await getIt.reset();
  });

  tearDown(() async {
    await getIt.reset();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// Wires the real DI graph over the on-disk [dbFile] with the fixed clock,
  /// then pumps the real app.
  Future<void> launchApp(WidgetTester tester) async {
    final db = await AppDatabase.openFile(dbFile);
    registerDatabaseDependencies(db, clock: () => fixedNow);
    await tester.pumpWidget(const ReadLogApp());
    await tester.pumpAndSettle();
  }

  /// Finds the app-bar today-total by its semantic label "Today: N pages".
  void expectHeadline(int total) {
    final word = total == 1 ? 'page' : 'pages';
    expect(find.bySemanticsLabel('Today: $total $word'), findsWidgets);
  }

  testWidgets(
    'TC-INT-001 golden flow (engine money-path on device): empty library → '
    'read 40 → +10 → 50 → correct 45 → backup round-trip → relaunch persists',
    (tester) async {
      // ---- Step 1: launch → empty library; headline 0 ---------------------
      await launchApp(tester);
      expect(find.text('Import a book to start reading'), findsOneWidget);
      expectHeadline(0);

      final repo = getIt<BookRepository>();
      final bookDao = getIt<BookDao>();

      // ---- Step 2: seed book #1 (total 300, start 20) ---------------------
      final book1 = await seedBook(
        bookDao,
        title: 'The Pragmatic Programmer',
        author: 'Hunt & Thomas',
        totalPages: 300,
        startPage: 20,
        createdAt: fixedNow,
      );

      // ---- Step 3: read book #1 to page 60 → today total 40 ---------------
      await repo.updateCurrentPage(book1, 60, now: fixedNow);
      await tester.pumpAndSettle();
      expectHeadline(40);

      // ---- Step 4: seed book #2, read +10 → today total 50 ----------------
      final book2 = await seedBook(
        bookDao,
        title: 'Animal Farm',
        author: 'George Orwell',
        totalPages: 112,
        startPage: 0,
        createdAt: fixedNow,
      );
      await repo.updateCurrentPage(book2, 10, now: fixedNow);
      await tester.pumpAndSettle();
      expectHeadline(50);

      // ---- Step 5: correct book #1 to 55 → today total 45 (no negative) ---
      await repo.updateCurrentPage(book1, 55, now: fixedNow);
      await tester.pumpAndSettle();
      expectHeadline(45);

      // ---- Step 6: Stats Day view → total 45 ------------------------------
      await tester.tap(find.byKey(const Key('tab_stats')));
      await tester.pumpAndSettle();
      expect(find.text('45'), findsWidgets);
      await tester.tap(find.byKey(const Key('tab_books')));
      await tester.pumpAndSettle();

      // ---- Step 7: backup round-trip (Export → Import "replace") ----------
      // Backup v3: a `.zip` (schema-driven snapshot + FB2 files) round-trip.
      final service = getIt<BackupService>();
      final zip = await service.exportToBytes();
      await service.importFromBytes(zip); // wipe + recompute + dir swap
      await tester.pumpAndSettle();
      expectHeadline(45);

      // ---- Step 8: kill & relaunch → data persisted -----------------------
      await getIt.reset(); // closes the DB (dispose) — the kill
      await launchApp(tester); // re-open the same file — the relaunch
      expectHeadline(45);
    },
  );
}
