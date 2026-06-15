// Epic A backup specs (TC-A-BACKUP-001/002 — AC-NF). The generic snapshot +
// generic restore auto-include the new single-row `reader_controls` table, so a
// non-default controls config round-trips export→wipe→import with NO
// backup-code change (control prefs ARE worth restoring — no denylist entry,
// unlike device-local reminders). Real in-memory Drift + a real temp `books/`
// dir (no mocks), mirroring `backup_service_v3_test.dart`.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/reader_controls_dao.dart';
import 'package:read_log/features/backup/data/backup_service.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/reader/data/reader_controls_store_impl.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late Directory booksRoot;
  late Directory booksDir;
  late BookFileStore fileStore;
  late BackupService service;

  final clock = DateTime(2026, 6, 5, 9);

  setUp(() {
    db = newTestDatabase();
    booksRoot = Directory.systemTemp.createTempSync('readlog_ctrl_');
    booksDir = Directory(p.join(booksRoot.path, 'books'));
    fileStore = BookFileStore(booksDir: booksDir, newId: () => 'unused');
    service = BackupService(db, fileStore, clock: () => clock);
  });

  tearDown(() async {
    await db.close();
    if (booksRoot.existsSync()) booksRoot.deleteSync(recursive: true);
  });

  final fb2Bytes = utf8.encode('<FictionBook>seed</FictionBook>');

  Future<int> seedBookWithFile() async {
    await booksDir.create(recursive: true);
    const relPath = 'book-1.fb2';
    await File(p.join(booksDir.path, relPath)).writeAsBytes(fb2Bytes);
    return db.bookDao.insertBook(
      BooksCompanion.insert(
        title: 'War and Peace',
        author: const Value('Leo Tolstoy'),
        totalPages: 100,
        createdAt: DateTime(2026, 6, 1),
        uuid: const Value('uuid-1'),
        format: const Value('fb2'),
        filePath: const Value(relPath),
        fileHash: const Value('hash-1'),
        totalChars: const Value(90000),
      ),
    );
  }

  Future<int> controlsRowCount() async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM reader_controls')
        .getSingle();
    return row.read<int>('c');
  }

  /// A non-default controls config (custom volume mapping + customised tap map).
  ReaderControlsConfig customConfig() {
    final defaults = ReaderControlsConfig.defaults();
    final single = List<ReaderAction>.of(defaults.tapSingleActions);
    single[0] = ReaderAction.scrollDown;
    single[12] = ReaderAction.brightnessUp;
    final double = List<ReaderAction>.of(defaults.tapDoubleActions);
    double[5] = ReaderAction.toggleDayNight;
    return defaults.copyWith(
      brightness: 0.4,
      volumeKeysEnabled: false,
      volumeUpAction: ReaderAction.brightnessUp,
      volumeDownAction: ReaderAction.toggleDayNight,
      tapSingleActions: single,
      tapDoubleActions: double,
    );
  }

  test('TC-A-BACKUP-001 export→import round-trips a non-default controls row',
      () async {
    await seedBookWithFile();
    final store = ReaderControlsStoreImpl(ReaderControlsDao(db));
    final seeded = customConfig();
    await store.save(seeded);

    final zip = await service.exportToBytes();
    // Wipe the controls table (simulate a fresh device).
    await db.customStatement('DELETE FROM reader_controls');
    expect(await controlsRowCount(), 0);

    await service.importFromBytes(zip);

    // The restored row decodes to exactly the seeded config (scalars + both
    // 90-token maps).
    final restored =
        await ReaderControlsStoreImpl(ReaderControlsDao(db)).watch().first;
    expect(restored, seeded);
    expect(restored.brightness, 0.4);
    expect(restored.volumeKeysEnabled, isFalse);
    expect(restored.volumeUpAction, ReaderAction.brightnessUp);
    expect(restored.volumeDownAction, ReaderAction.toggleDayNight);
    expect(restored.tapSingleActions[0], ReaderAction.scrollDown);
    expect(restored.tapSingleActions[12], ReaderAction.brightnessUp);
    expect(restored.tapDoubleActions[5], ReaderAction.toggleDayNight);
  });

  test('TC-A-BACKUP-002 single-row table restores to exactly one row',
      () async {
    await seedBookWithFile();
    await ReaderControlsStoreImpl(ReaderControlsDao(db)).save(customConfig());
    expect(await controlsRowCount(), 1);

    final zip = await service.exportToBytes();
    // Import into a FRESH db (no controls row yet).
    final fresh = newTestDatabase();
    addTearDown(fresh.close);
    final freshRoot = Directory.systemTemp.createTempSync('readlog_ctrl2_');
    addTearDown(() {
      if (freshRoot.existsSync()) freshRoot.deleteSync(recursive: true);
    });
    final freshStore = BookFileStore(
      booksDir: Directory(p.join(freshRoot.path, 'books')),
      newId: () => 'unused',
    );
    final freshService = BackupService(fresh, freshStore, clock: () => clock);

    await freshService.importFromBytes(zip);

    // Exactly one row after import...
    final freshCount = await fresh
        .customSelect('SELECT COUNT(*) AS c FROM reader_controls')
        .getSingle();
    expect(freshCount.read<int>('c'), 1);

    // ...and a subsequent store read (which would lazily init if absent) does
    // NOT add a second row — the restored row pre-exists.
    await ReaderControlsStoreImpl(ReaderControlsDao(fresh)).watch().first;
    await Future<void>.delayed(Duration.zero);
    final after = await fresh
        .customSelect('SELECT COUNT(*) AS c FROM reader_controls')
        .getSingle();
    expect(after.read<int>('c'), 1);
  });
}
