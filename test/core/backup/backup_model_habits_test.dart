// BackupModel v2 serialization specs (test-specs §10.1 — TC-HBAK-001..008).
//
// Pure unit tests of the v2 envelope: the new BackupHabit DTO + per-book
// reminder/category fields, a lossless v2 round-trip, the v2 envelope shape,
// version rejection (> 2 only), backward reading of a v1 file, and the strict
// FormatException paths (bad habit type / bad HH:mm / count target < 1) that
// reuse the single HabitType.fromStorage mapping and the shared HH:mm validator.
// No Flutter, no DB.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/backup/backup_model.dart';
import 'package:read_log/features/habits/domain/habit.dart';

void main() {
  // A realistic v2 payload: 2 books (one with a reminder at 20:30), N entries,
  // 2 habits (1 count target 50, 1 yes/no), all categoryId null.
  BackupModel sampleV2() => BackupModel.export(
        exportedAt: DateTime.utc(2026, 6, 15, 9),
        books: [
          BackupBook(
            id: 1,
            title: 'Dune',
            author: 'Frank Herbert',
            totalPages: 412,
            startPage: 0,
            currentPage: 90,
            createdAt: DateTime.utc(2026, 6, 1, 8),
            finishedAt: null,
            reminderEnabled: true,
            reminderTime: '20:30',
          ),
          BackupBook(
            id: 2,
            title: 'Sapiens',
            author: 'Yuval Noah Harari',
            totalPages: 443,
            startPage: 0,
            currentPage: 120,
            createdAt: DateTime.utc(2026, 6, 2, 8),
            finishedAt: null,
            // reminder off ⇒ time must serialize as null.
          ),
        ],
        readingEntries: [
          BackupReadingEntry(
            id: 10,
            bookId: 1,
            date: '2026-06-13',
            endPage: 60,
            pagesRead: 60,
            updatedAt: DateTime.utc(2026, 6, 13, 20),
          ),
          BackupReadingEntry(
            id: 11,
            bookId: 1,
            date: '2026-06-15',
            endPage: 90,
            pagesRead: 30,
            updatedAt: DateTime.utc(2026, 6, 15, 8),
          ),
        ],
        habits: [
          BackupHabit(
            id: 100,
            name: 'Read 50 pages a day',
            type: HabitType.count,
            targetPages: 50,
            createdAt: DateTime.utc(2026, 6, 1),
            sortOrder: 0,
          ),
          BackupHabit(
            id: 101,
            name: 'Read every day',
            type: HabitType.yesno,
            createdAt: DateTime.utc(2026, 6, 1),
            archivedAt: DateTime.utc(2026, 6, 10),
            sortOrder: 1,
          ),
        ],
      );

  group('TC-HBAK-001 round-trip model (v2, lossless incl. habits + reminders)',
      () {
    test('toJson → fromJson reproduces books (with reminder + category)', () {
      final original = sampleV2();
      final restored = BackupModel.fromJsonString(original.toPrettyJson());

      expect(restored.schemaVersion, 2);
      expect(restored.books.length, 2);

      final dune = restored.books[0];
      expect(dune.reminderEnabled, isTrue);
      expect(dune.reminderTime, '20:30');
      expect(dune.categoryId, isNull);

      final sapiens = restored.books[1];
      expect(sapiens.reminderEnabled, isFalse);
      expect(sapiens.reminderTime, isNull);
      expect(sapiens.categoryId, isNull);
    });

    test('toJson → fromJson reproduces every habit field', () {
      final original = sampleV2();
      final restored = BackupModel.fromJsonString(original.toPrettyJson());

      expect(restored.habits.length, 2);

      final count = restored.habits[0];
      expect(count.id, 100);
      expect(count.name, 'Read 50 pages a day');
      expect(count.type, HabitType.count);
      expect(count.targetPages, 50);
      expect(count.createdAt, DateTime.utc(2026, 6, 1));
      expect(count.archivedAt, isNull);
      expect(count.sortOrder, 0);
      expect(count.categoryId, isNull);

      final yesno = restored.habits[1];
      expect(yesno.type, HabitType.yesno);
      expect(yesno.targetPages, isNull);
      expect(yesno.archivedAt, DateTime.utc(2026, 6, 10));
      expect(yesno.sortOrder, 1);
    });
  });

  group('TC-HBAK-002 envelope v2', () {
    test('schemaVersion == 2 and the envelope carries habits[]', () {
      final json =
          jsonDecode(sampleV2().toPrettyJson()) as Map<String, dynamic>;
      expect(json['schemaVersion'], 2);
      expect(json['schemaVersion'], kBackupSchemaVersion);
      expect(json['habits'], isA<List<dynamic>>());
      expect((json['habits'] as List).length, 2);
    });

    test('each book carries reminderEnabled, reminderTime, categoryId', () {
      final json =
          jsonDecode(sampleV2().toPrettyJson()) as Map<String, dynamic>;
      final firstBook = (json['books'] as List).first as Map<String, dynamic>;
      expect(
        firstBook.keys,
        containsAll(<String>{'reminderEnabled', 'reminderTime', 'categoryId'}),
      );
      expect(firstBook['reminderEnabled'], true);
      expect(firstBook['reminderTime'], '20:30');
      expect(firstBook['categoryId'], isNull);
    });

    test('a disabled reminder serializes reminderTime as null', () {
      final json =
          jsonDecode(sampleV2().toPrettyJson()) as Map<String, dynamic>;
      final sapiens = (json['books'] as List)[1] as Map<String, dynamic>;
      expect(sapiens['reminderEnabled'], false);
      expect(sapiens['reminderTime'], isNull);
    });

    test('each habit carries the expected keys', () {
      final json =
          jsonDecode(sampleV2().toPrettyJson()) as Map<String, dynamic>;
      final habit = (json['habits'] as List).first as Map<String, dynamic>;
      expect(
        habit.keys,
        containsAll(<String>{
          'id',
          'name',
          'type',
          'targetPages',
          'createdAt',
          'archivedAt',
          'sortOrder',
          'categoryId',
        }),
      );
      // type is the canonical storage token, not the enum index.
      expect(habit['type'], 'count');
    });
  });

  group('TC-HBAK-003 / 004 version rejection (> 2 only)', () {
    test('TC-HBAK-003: schemaVersion 3 → BackupVersionException', () {
      const future = '{"schemaVersion":3,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[],'
          '"habits":[]}';
      expect(
        () => BackupModel.fromJsonString(future),
        throwsA(isA<BackupVersionException>()),
      );
    });

    test('TC-HBAK-004: schemaVersion 0 → BackupVersionException', () {
      const zero = '{"schemaVersion":0,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[]}';
      expect(
        () => BackupModel.fromJsonString(zero),
        throwsA(isA<BackupVersionException>()),
      );
    });

    test('a high version is rejected BEFORE any row parsing (precedence)', () {
      const json = '{"schemaVersion":99,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[{"garbage":true}],'
          '"readingEntries":"not-a-list","habits":[{"bad":1}]}';
      expect(
        () => BackupModel.fromJsonString(json),
        throwsA(isA<BackupVersionException>()),
      );
    });

    test('version 1 and 2 are both readable (no exception)', () {
      const v1 = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[]}';
      const v2 = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[],'
          '"habits":[]}';
      expect(BackupModel.fromJsonString(v1).schemaVersion, 1);
      expect(BackupModel.fromJsonString(v2).schemaVersion, 2);
    });
  });

  group('TC-HBAK-005 reads a v1 file (backward-compatible)', () {
    // A genuine v1 file: schemaVersion 1, NO habits key, books WITHOUT any
    // reminder/category fields.
    const v1Json = '{"schemaVersion":1,"exportedAt":'
        '"2026-06-15T09:00:00.000Z","books":[{"id":1,"title":"Dune",'
        '"author":"Frank Herbert","totalPages":412,"startPage":0,'
        '"currentPage":90,"createdAt":"2026-06-01T08:00:00.000Z",'
        '"finishedAt":null}],"readingEntries":[{"id":10,"bookId":1,'
        '"date":"2026-06-13","endPage":60,"pagesRead":60,'
        '"updatedAt":"2026-06-13T20:00:00.000Z"}]}';

    test('imports cleanly: habits empty, reminder off, categoryId null', () {
      final model = BackupModel.fromJsonString(v1Json);
      expect(model.schemaVersion, 1);
      expect(model.habits, isEmpty);

      final book = model.books.single;
      expect(book.reminderEnabled, isFalse);
      expect(book.reminderTime, isNull);
      expect(book.categoryId, isNull);
      // The v1 book/entry data still reads verbatim.
      expect(book.title, 'Dune');
      expect(model.readingEntries.single.endPage, 60);
    });
  });

  group('TC-HBAK-006 strict FormatException paths (reused validators)', () {
    BackupModel parse(String json) => BackupModel.fromJsonString(json);

    test('006a: a habit with an unknown type → FormatException', () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[],'
          '"habits":[{"id":1,"name":"X","type":"weekly",'
          '"createdAt":"2026-06-01T00:00:00.000Z","sortOrder":0}]}';
      expect(() => parse(json), throwsFormatException);
    });

    test('006b: a book with a bad reminderTime ("8am") → FormatException', () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[{"id":1,"title":"Dune",'
          '"totalPages":412,"createdAt":"2026-06-01T00:00:00.000Z",'
          '"reminderEnabled":true,"reminderTime":"8am"}],'
          '"readingEntries":[],"habits":[]}';
      expect(() => parse(json), throwsFormatException);
    });

    test('006c: a count habit with targetPages 0 → FormatException', () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[],'
          '"habits":[{"id":1,"name":"X","type":"count","targetPages":0,'
          '"createdAt":"2026-06-01T00:00:00.000Z","sortOrder":0}]}';
      expect(() => parse(json), throwsFormatException);
    });

    test('a count habit with a MISSING targetPages → FormatException', () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[],'
          '"habits":[{"id":1,"name":"X","type":"count",'
          '"createdAt":"2026-06-01T00:00:00.000Z","sortOrder":0}]}';
      expect(() => parse(json), throwsFormatException);
    });
  });

  group('TC-HBAK-007 null/absent categoryId tolerated', () {
    test('explicit categoryId: null on a book and a habit parses', () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[{"id":1,"title":"Dune",'
          '"totalPages":412,"createdAt":"2026-06-01T00:00:00.000Z",'
          '"categoryId":null}],"readingEntries":[],'
          '"habits":[{"id":1,"name":"Read every day","type":"yesno",'
          '"createdAt":"2026-06-01T00:00:00.000Z","sortOrder":0,'
          '"categoryId":null}]}';
      final model = BackupModel.fromJsonString(json);
      expect(model.books.single.categoryId, isNull);
      expect(model.habits.single.categoryId, isNull);
    });

    test('OMITTED categoryId on a v2 book and habit parses (orDefault null)',
        () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[{"id":1,"title":"Dune",'
          '"totalPages":412,"createdAt":"2026-06-01T00:00:00.000Z"}],'
          '"readingEntries":[],"habits":[{"id":1,"name":"Read every day",'
          '"type":"yesno","createdAt":"2026-06-01T00:00:00.000Z",'
          '"sortOrder":0}]}';
      final model = BackupModel.fromJsonString(json);
      expect(model.books.single.categoryId, isNull);
      expect(model.habits.single.categoryId, isNull);
    });
  });

  group('TC-HBAK-008 yes/no habit allows null targetPages', () {
    test('a yes/no habit with targetPages null parses (target stays null)', () {
      const json = '{"schemaVersion":2,"exportedAt":'
          '"2026-06-15T09:00:00.000Z","books":[],"readingEntries":[],'
          '"habits":[{"id":1,"name":"Read every day","type":"yesno",'
          '"targetPages":null,'
          '"createdAt":"2026-06-01T00:00:00.000Z","sortOrder":0}]}';
      final model = BackupModel.fromJsonString(json);
      expect(model.habits.single.type, HabitType.yesno);
      expect(model.habits.single.targetPages, isNull);
    });
  });
}
