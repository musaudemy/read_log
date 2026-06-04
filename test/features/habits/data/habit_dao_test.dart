// HabitDao specs (test-specs §4 / TC-HDAO-*). Real in-memory Drift, fresh per
// test; CRUD + soft-archive + sortOrder ordering + reactivity.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/habit_dao.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late HabitDao dao;

  setUp(() {
    db = newTestDatabase();
    dao = db.habitDao;
  });

  tearDown(() => db.close());

  test('TC-HDAO-001 insert count habit persists all fields with defaults',
      () async {
    final id = await dao.insertHabit(
      HabitsCompanion.insert(
        name: 'Read 50 pages a day',
        type: 'count',
        targetPages: const Value(50),
        // Local (not .utc): Drift reads datetimes back in local time, so a
        // local seed round-trips to an equal DateTime.
        createdAt: DateTime(2026, 6, 1),
      ),
    );
    final row = await dao.getById(id);
    expect(row, isNotNull);
    expect(row!.id, id);
    expect(row.name, 'Read 50 pages a day');
    expect(row.type, 'count');
    expect(row.targetPages, 50);
    expect(row.archivedAt, isNull);
    expect(row.sortOrder, 0); // default
    expect(row.categoryId, isNull);
  });

  test('TC-HDAO-002 insert yes/no habit has null target', () async {
    final id = await seedHabit(
      dao,
      name: 'Read every day',
      type: 'yesno',
      targetPages: null,
    );
    final row = await dao.getById(id);
    expect(row!.type, 'yesno');
    expect(row.targetPages, isNull);
  });

  test('TC-HDAO-003 getById returns the habit / null for a missing id',
      () async {
    final id = await seedHabit(dao);
    expect(await dao.getById(id), isNotNull);
    expect(await dao.getById(999), isNull);
  });

  test('TC-HDAO-004 updateHabit persists changes, leaves other fields',
      () async {
    final id = await seedHabit(dao, name: 'Read 50 a day', targetPages: 50);
    final affected = await dao.updateHabit(
      id,
      const HabitsCompanion(
        name: Value('Read 60 a day'),
        targetPages: Value(60),
      ),
    );
    expect(affected, 1);
    final row = await dao.getById(id);
    expect(row!.name, 'Read 60 a day');
    expect(row.targetPages, 60);
    expect(row.type, 'count'); // unchanged
  });

  test('TC-HDAO-005 archive hides from active, keeps in all with archivedAt',
      () async {
    final id1 = await seedHabit(dao, name: 'A', sortOrder: 0);
    await seedHabit(dao, name: 'B', sortOrder: 1);
    final at = DateTime(2026, 6, 15);

    await dao.archive(id1, at);

    final active = await dao.watchActiveHabits().first;
    expect(active.map((h) => h.name), ['B']);

    final all = await dao.watchAllHabits().first;
    expect(all.map((h) => h.name), containsAll(['A', 'B']));
    final archived = all.firstWhere((h) => h.id == id1);
    expect(archived.archivedAt, at);
  });

  test('TC-HDAO-006 delete removes the row', () async {
    final id = await seedHabit(dao);
    await dao.deleteHabit(id);
    expect(await dao.getById(id), isNull);
    expect(await dao.watchAllHabits().first, isEmpty);
  });

  test('TC-HDAO-007 watchActiveHabits is ordered by sortOrder asc', () async {
    // Insert out of sortOrder order to prove the ORDER BY, not insert order.
    await seedHabit(dao, name: 'third', sortOrder: 2);
    await seedHabit(dao, name: 'first', sortOrder: 0);
    await seedHabit(dao, name: 'second', sortOrder: 1);

    final active = await dao.watchActiveHabits().first;
    expect(active.map((h) => h.name), ['first', 'second', 'third']);
  });

  test('TC-HDAO-008 nextSortOrder returns max+1 (0 for empty table)', () async {
    expect(await dao.nextSortOrder(), 0);
    await seedHabit(dao, sortOrder: 0);
    await seedHabit(dao, sortOrder: 1);
    expect(await dao.nextSortOrder(), 2);
  });

  test('TC-HDAO-009 watchActiveHabits re-emits on insert (reactive)', () async {
    // Collect emissions over time, then assert the stream both started empty
    // and re-emitted a one-item list after the insert (proving the .watch()
    // rides DB writes). Using a buffering stream queue avoids the subscribe vs
    // first-write race that an inline emitsInOrder is sensitive to.
    final emissions = <List<HabitRow>>[];
    final sub = dao.watchActiveHabits().listen(emissions.add);
    addTearDown(sub.cancel);

    // Let the initial (empty) emission arrive, then write.
    await pumpEventQueue();
    await seedHabit(dao);
    await pumpEventQueue();

    expect(emissions.first, isEmpty);
    expect(emissions.last, hasLength(1));
  });

  test('TC-HDAO-010 unarchive restores into the active list', () async {
    final id = await seedHabit(dao, archivedAt: DateTime(2026, 6, 10));
    expect(await dao.watchActiveHabits().first, isEmpty);

    await dao.unarchive(id);
    final active = await dao.watchActiveHabits().first;
    expect(active.map((h) => h.id), [id]);
    expect(active.single.archivedAt, isNull);
  });
}
