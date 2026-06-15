// A0b — `ReaderControlsDao` specs (TC-A-DAO-001/002/003). Real in-memory Drift
// (no mocks) so the single-row upsert and the reactive stream are exercised.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/reader_controls_dao.dart';

import '../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late ReaderControlsDao dao;

  setUp(() {
    db = newTestDatabase();
    dao = ReaderControlsDao(db);
  });

  tearDown(() => db.close());

  Future<int> rowCount() async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM reader_controls')
        .getSingle();
    return row.read<int>('c');
  }

  test('TC-A-DAO-001 upsert-by-id-1 writes and reads back the single row',
      () async {
    await dao.upsert(
      const ReaderControlsCompanion(
        brightness: Value(0.4),
        volumeKeysEnabled: Value(false),
        tapSingleMap: Value('a,b,c'),
      ),
    );

    final row = await dao.getRow();
    expect(row, isNotNull);
    expect(row!.id, ReaderControlsDao.singleRowId);
    expect(row.brightness, 0.4);
    expect(row.volumeKeysEnabled, isFalse);
    expect(row.tapSingleMap, 'a,b,c');
    expect(await rowCount(), 1);

    // A second upsert with a different brightness overwrites the SAME row.
    await dao.upsert(const ReaderControlsCompanion(brightness: Value(0.9)));
    final after = await dao.getRow();
    expect(after!.brightness, 0.9);
    expect(await rowCount(), 1); // still exactly one row.
  });

  test('TC-A-DAO-002 watchRow emits on every write (reactive)', () async {
    final emissions = <double?>[];
    final sub = dao.watchRow().listen((r) => emissions.add(r?.brightness));
    await Future<void>.delayed(Duration.zero);

    await dao.upsert(const ReaderControlsCompanion(brightness: Value(0.5)));
    await Future<void>.delayed(Duration.zero);
    await dao.upsert(const ReaderControlsCompanion(brightness: Value(0.7)));
    await Future<void>.delayed(Duration.zero);

    // First emission is the empty-table null, then the two successive states.
    expect(emissions.first, isNull);
    expect(emissions.contains(0.5), isTrue);
    expect(emissions.last, 0.7);
    await sub.cancel();
  });

  test('TC-A-DAO-003 empty table → watchRow / getRow yield no row (no default)',
      () async {
    // The DAO does NOT fabricate a default — lazy-init is the store's job.
    expect(await dao.getRow(), isNull);
    expect(await dao.watchRow().first, isNull);
    expect(await rowCount(), 0);
  });
}
