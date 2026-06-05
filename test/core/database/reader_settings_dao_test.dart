// ReaderSettings DAO specs — global defaults vs per-book overrides with the
// locked **field-level merge** rule (test-specs sp-r1 §2.1.3 / TC-R1-RS-* /
// C5 / L8). Real in-memory Drift — no mocks.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/reader_settings_dao.dart';

import '../../helpers/db_harness.dart';

void main() {
  late final db = newTestDatabase();
  late ReaderSettingsDao dao;

  setUp(() {
    dao = db.readerSettingsDao;
  });

  tearDown(() async {
    // Clear any rows between tests (single shared db for speed; explicit wipe).
    await db.delete(db.readerSettings).go();
  });

  tearDownAll(() async {
    await db.close();
  });

  /// Seeds a book so per-book settings have a valid FK target; returns its id.
  Future<int> seedBookRow() => seedBook(db.bookDao, title: 'Dune');

  test('TC-R1-RS-001 global default applies when no per-book row', () async {
    await dao.upsertGlobal(
      const ReaderSettingsCompanion(
        fontScale: Value(1.0),
        fontFamily: Value('serif'),
        themeMode: Value('day'),
        orientationLock: Value('none'),
      ),
    );

    final eff = await dao.effectiveFor(7);
    expect(eff.fontScale, 1.0);
    expect(eff.fontFamily, 'serif');
    expect(eff.themeMode, 'day');
    expect(eff.orientationLock, 'none');
  });

  test('TC-R1-RS-002 per-book override beats global; other books use global',
      () async {
    final bookId = await seedBookRow();
    await dao.upsertGlobal(
      const ReaderSettingsCompanion(
        fontScale: Value(1.0),
        fontFamily: Value('serif'),
      ),
    );
    await dao.upsertForBook(
      bookId,
      const ReaderSettingsCompanion(
        fontScale: Value(1.4),
        fontFamily: Value('sans'),
      ),
    );

    final overridden = await dao.effectiveFor(bookId);
    expect(overridden.fontFamily, 'sans');
    expect(overridden.fontScale, 1.4);

    // A different book id (no per-book row) still resolves to the global.
    final other = await dao.effectiveFor(99999);
    expect(other.fontFamily, 'serif');
    expect(other.fontScale, 1.0);
  });

  test(
      'TC-R1-RS-003 partial override is FIELD-LEVEL: unset fields fall back '
      'per field', () async {
    final bookId = await seedBookRow();
    await dao.upsertGlobal(
      const ReaderSettingsCompanion(
        fontScale: Value(1.0),
        fontFamily: Value('serif'),
        themeMode: Value('day'),
      ),
    );
    // Per-book overrides ONLY themeMode → night; everything else must inherit.
    await dao.upsertForBook(
      bookId,
      const ReaderSettingsCompanion(themeMode: Value('night')),
    );

    final eff = await dao.effectiveFor(bookId);
    expect(eff.themeMode, 'night'); // overridden
    expect(eff.fontFamily, 'serif'); // inherited from global
    expect(eff.fontScale, 1.0); // inherited from global
    // A field neither global nor per-book set → hardcoded default.
    expect(eff.orientationLock, ReaderSettingsDefaults.orientationLock);
  });

  test('TC-R1-RS-004 per-book upsert is idempotent (exactly one row)',
      () async {
    final bookId = await seedBookRow();
    await dao.upsertForBook(
      bookId,
      const ReaderSettingsCompanion(fontFamily: Value('sans')),
    );
    await dao.upsertForBook(
      bookId,
      const ReaderSettingsCompanion(fontFamily: Value('serif')),
    );

    final rows = await (db.select(db.readerSettings)
          ..where((s) => s.bookId.equals(bookId)))
        .get();
    expect(rows, hasLength(1));
    expect(rows.single.fontFamily, 'serif');
  });

  test('TC-R1-RS-005 watchEffectiveFor re-emits on global then per-book writes',
      () async {
    final bookId = await seedBookRow();
    final emissions = <ResolvedReaderSettings>[];
    final sub = dao.watchEffectiveFor(bookId).listen(emissions.add);
    addTearDown(sub.cancel);

    // Initial emission = all hardcoded defaults.
    await pumpEventQueue();
    expect(emissions.last.fontFamily, ReaderSettingsDefaults.fontFamily);

    // Change global → effective updates.
    await dao.upsertGlobal(
      const ReaderSettingsCompanion(fontFamily: Value('sans')),
    );
    await pumpEventQueue();
    expect(emissions.last.fontFamily, 'sans');

    // Per-book override → effective updates again.
    await dao.upsertForBook(
      bookId,
      const ReaderSettingsCompanion(fontFamily: Value('serif')),
    );
    await pumpEventQueue();
    expect(emissions.last.fontFamily, 'serif');
  });

  test('TC-R1-RS-006 missing global + missing per-book → hardcoded defaults',
      () async {
    // No rows at all; effectiveFor must not crash and returns defaults.
    final eff = await dao.effectiveFor(123);
    expect(eff.fontScale, ReaderSettingsDefaults.fontScale);
    expect(eff.fontFamily, ReaderSettingsDefaults.fontFamily);
    expect(eff.themeMode, ReaderSettingsDefaults.themeMode);
    expect(eff.orientationLock, ReaderSettingsDefaults.orientationLock);
  });
}
