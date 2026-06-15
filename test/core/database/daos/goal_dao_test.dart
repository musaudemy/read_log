// GoalDao CRUD specs (TC-G-GOAL-001..003). Real in-memory Drift via
// `newTestDatabase()` (no mocks): the period-keyed UPSERT, the UNIQUE(period)
// constraint, the reactive watch, and the idempotent clear.
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/goal_dao.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late GoalDao dao;

  setUp(() {
    db = newTestDatabase();
    dao = db.goalDao;
  });
  tearDown(() async => db.close());

  Future<int> goalRowCount() async {
    final row =
        await db.customSelect('SELECT COUNT(*) AS c FROM goals').getSingle();
    return row.read<int>('c');
  }

  test('TC-G-GOAL-001 set creates one Goals(period=daily) row', () async {
    expect(await dao.getGoalForPeriod(GoalDao.dailyPeriod), isNull);

    final now = DateTime(2026, 6, 15);
    await dao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 50,
      now: now,
    );

    expect(await goalRowCount(), 1);
    final goal = await dao.getGoalForPeriod(GoalDao.dailyPeriod);
    expect(goal, isNotNull);
    expect(goal!.period, 'daily');
    expect(goal.targetPages, 50);
    expect(goal.createdAt, now);
    expect(goal.updatedAt, now);
  });

  test('TC-G-GOAL-002 update upserts in place (UNIQUE period, no 2nd row)',
      () async {
    final t0 = DateTime(2026, 6, 15);
    final t1 = DateTime(2026, 6, 16);
    await dao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 50,
      now: t0,
    );
    await dao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 100,
      now: t1,
    );

    expect(await goalRowCount(), 1);
    final goal = await dao.getGoalForPeriod(GoalDao.dailyPeriod);
    expect(goal!.targetPages, 100);
    expect(goal.period, 'daily');
    // The upsert preserves createdAt and bumps updatedAt.
    expect(goal.createdAt, t0);
    expect(goal.updatedAt, t1);

    // A raw duplicate INSERT for the same period must violate UNIQUE(period).
    await expectLater(
      db.customInsert(
        'INSERT INTO goals (period, target_pages, created_at, updated_at) '
        'VALUES (?, ?, ?, ?)',
        variables: [
          const Variable<String>('daily'),
          const Variable<int>(30),
          Variable<int>(t1.toUtc().millisecondsSinceEpoch ~/ 1000),
          Variable<int>(t1.toUtc().millisecondsSinceEpoch ~/ 1000),
        ],
      ),
      throwsA(anything),
    );
  });

  test('TC-G-GOAL-003a clear deletes the row → no goal', () async {
    await dao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 50,
      now: DateTime(2026, 6, 15),
    );
    await dao.deleteGoalForPeriod(GoalDao.dailyPeriod);

    expect(await goalRowCount(), 0);
    expect(await dao.getGoalForPeriod(GoalDao.dailyPeriod), isNull);
  });

  test('TC-G-GOAL-003b no row = no goal (idempotent clear)', () async {
    // Clearing on a fresh DB is a no-op, no throw.
    await dao.deleteGoalForPeriod(GoalDao.dailyPeriod);
    expect(await dao.getGoalForPeriod(GoalDao.dailyPeriod), isNull);
    expect(await goalRowCount(), 0);
  });

  test('TC-G-GOAL-003c reactive watch emits set then cleared transitions',
      () async {
    final emissions = <GoalRow?>[];
    final sub =
        dao.watchGoalForPeriod(GoalDao.dailyPeriod).listen(emissions.add);

    await dao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 50,
      now: DateTime(2026, 6, 15),
    );
    // Let the set emission settle before clearing.
    await Future<void>.delayed(Duration.zero);
    await dao.deleteGoalForPeriod(GoalDao.dailyPeriod);
    await Future<void>.delayed(Duration.zero);

    await sub.cancel();

    // The set then clear transitions are observed (the leading null may be
    // elided per Drift watch semantics).
    expect(emissions.any((g) => g != null && g.targetPages == 50), isTrue);
    expect(emissions.last, isNull);
  });

  test('getAllGoals returns the period rows ascending by id', () async {
    await dao.setGoalForPeriod(
      period: GoalDao.dailyPeriod,
      targetPages: 50,
      now: DateTime(2026, 6, 15),
    );
    final all = await dao.getAllGoals();
    expect(all, hasLength(1));
    expect(all.single.period, 'daily');
    expect(all.single.targetPages, 50);
  });
}
