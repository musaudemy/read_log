// DB-open failure + migration specs (test-specs §4.7).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/database_open_exception.dart';

import '../../helpers/db_harness.dart';

void main() {
  group('DB open failure (F4)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('read_log_open_test');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('TC-DAO-OPEN-001 corrupt DB file -> DatabaseOpenException', () async {
      // Write garbage where a SQLite file is expected → open must fail loudly
      // but with the NAMED exception, never an uncaught/raw error.
      final corrupt = File(p.join(tempDir.path, 'corrupt.sqlite'));
      await corrupt.writeAsString('this is definitely not a sqlite database');

      await expectLater(
        AppDatabase.openFile(corrupt),
        throwsA(isA<DatabaseOpenException>()),
      );
    });

    test('TC-DAO-OPEN-002 healthy file opens; schemaVersion == 8', () async {
      final healthy = File(p.join(tempDir.path, 'healthy.sqlite'));
      final db = await AppDatabase.openFile(healthy);
      addTearDown(db.close);
      expect(db.schemaVersion, 8);
      // The schema is live: a query against a table succeeds.
      expect(await db.bookDao.watchActiveBooks().first, isEmpty);
    });
  });

  group('migration / open invariants', () {
    test('TC-DAO-MIG-001 fresh v7 DB: tables exist + FKs ON (onCreate path)',
        () async {
      final db = newTestDatabase();
      addTearDown(db.close);
      // beforeOpen ran → foreign_keys ON.
      expect(await foreignKeysEnabled(db), isTrue);
      // onCreate built all tables (queries do not throw).
      expect(await db.bookDao.watchActiveBooks().first, isEmpty);
      expect(
        await db.readingEntryDao
            .watchEntriesInRange('2000-01-01', '2999-12-31')
            .first,
        isEmpty,
      );
      expect(await db.goalDao.getGoalForPeriod('daily'), isNull);
      expect(db.schemaVersion, 8);
    });
  });
}
