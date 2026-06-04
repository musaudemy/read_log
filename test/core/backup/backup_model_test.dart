// BackupModel serialization specs (test-specs §11 — TC-BAK-001..004).
//
// Pure unit tests of the versioned backup envelope: lossless toJson/fromJson,
// the envelope shape + schemaVersion, version rejection, and malformed-input
// handling. No Flutter, no DB.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/backup/backup_model.dart';

void main() {
  // A realistic payload: two books (one finished partway-started, one active)
  // and several entries across days.
  BackupModel sampleModel() => BackupModel.export(
        exportedAt: DateTime.utc(2026, 6, 1, 9),
        books: [
          BackupBook(
            id: 1,
            title: 'Dune',
            author: 'Frank Herbert',
            totalPages: 412,
            startPage: 0,
            currentPage: 90,
            createdAt: DateTime.utc(2026, 5, 30, 8),
            finishedAt: null,
          ),
          BackupBook(
            id: 2,
            title: 'Animal Farm',
            author: 'George Orwell',
            totalPages: 112,
            startPage: 20,
            currentPage: 112,
            createdAt: DateTime.utc(2026, 5, 31, 8),
            finishedAt: DateTime.utc(2026, 6, 1, 21),
          ),
        ],
        readingEntries: [
          BackupReadingEntry(
            id: 10,
            bookId: 1,
            date: '2026-05-31',
            endPage: 50,
            pagesRead: 50,
            updatedAt: DateTime.utc(2026, 5, 31, 20),
          ),
          BackupReadingEntry(
            id: 11,
            bookId: 1,
            date: '2026-06-01',
            endPage: 90,
            pagesRead: 40,
            updatedAt: DateTime.utc(2026, 6, 1, 20),
          ),
          BackupReadingEntry(
            id: 12,
            bookId: 2,
            date: '2026-06-01',
            endPage: 112,
            pagesRead: 92,
            updatedAt: DateTime.utc(2026, 6, 1, 21),
          ),
        ],
      );

  group('TC-BAK-001 round-trip serialization (lossless)', () {
    test('toJson → fromJson reproduces every field', () {
      final original = sampleModel();
      final restored = BackupModel.fromJsonString(original.toPrettyJson());

      expect(restored.schemaVersion, original.schemaVersion);
      expect(restored.exportedAt, original.exportedAt);
      expect(restored.books.length, original.books.length);
      expect(restored.readingEntries.length, original.readingEntries.length);

      for (var i = 0; i < original.books.length; i++) {
        final a = original.books[i];
        final b = restored.books[i];
        expect(b.id, a.id);
        expect(b.title, a.title);
        expect(b.author, a.author);
        expect(b.totalPages, a.totalPages);
        expect(b.startPage, a.startPage);
        expect(b.currentPage, a.currentPage);
        expect(b.createdAt, a.createdAt);
        expect(b.finishedAt, a.finishedAt);
      }
      for (var i = 0; i < original.readingEntries.length; i++) {
        final a = original.readingEntries[i];
        final b = restored.readingEntries[i];
        expect(b.id, a.id);
        expect(b.bookId, a.bookId);
        expect(b.date, a.date);
        expect(b.endPage, a.endPage);
        expect(b.pagesRead, a.pagesRead);
        expect(b.updatedAt, a.updatedAt);
      }
    });

    test('null finishedAt survives the round-trip as null', () {
      final restored = BackupModel.fromJsonString(sampleModel().toPrettyJson());
      expect(restored.books.first.finishedAt, isNull);
      expect(restored.books[1].finishedAt, isNotNull);
    });
  });

  group('TC-BAK-002 envelope shape', () {
    test('JSON has schemaVersion, exportedAt, books[], readingEntries[]', () {
      final json =
          jsonDecode(sampleModel().toPrettyJson()) as Map<String, dynamic>;
      expect(
        json.keys,
        containsAll(<String>{
          'schemaVersion',
          'exportedAt',
          'books',
          'readingEntries',
          // v2 adds the habits list to the envelope (SP-H5).
          'habits',
        }),
      );
      expect(json['schemaVersion'], kBackupSchemaVersion);
      expect(json['schemaVersion'], 2);
      expect(json['books'], isA<List<dynamic>>());
      expect(json['readingEntries'], isA<List<dynamic>>());
      expect(json['habits'], isA<List<dynamic>>());
    });

    test('export() stamps the current schema version', () {
      expect(sampleModel().schemaVersion, kBackupSchemaVersion);
    });

    test('toPrettyJson is indented (human-readable)', () {
      expect(sampleModel().toPrettyJson(), contains('\n  '));
    });
  });

  group('TC-BAK-003 version rejection', () {
    test('schemaVersion 999 → BackupVersionException', () {
      const future = '{"schemaVersion":999,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[],"readingEntries":[]}';
      expect(
        () => BackupModel.fromJsonString(future),
        throwsA(isA<BackupVersionException>()),
      );
    });

    test('exception carries the found version and a friendly message', () {
      try {
        BackupModel.fromJson(const {
          'schemaVersion': 7,
          'exportedAt': '2026-06-01T09:00:00.000Z',
          'books': <dynamic>[],
          'readingEntries': <dynamic>[],
        });
        fail('expected BackupVersionException');
      } on BackupVersionException catch (e) {
        expect(e.foundVersion, 7);
        expect(e.message, contains('v7'));
      }
    });

    test('version is checked before rows are parsed (bad rows ignored)', () {
      // Rows are intentionally malformed; the version guard must fire first so
      // no FormatException leaks (TC-BAK-003 precedence). Uses v3 — an
      // UNreadable version now that v2 is the readable ceiling (SP-H5).
      const json = '{"schemaVersion":3,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[{"garbage":true}],'
          '"readingEntries":"not-a-list"}';
      expect(
        () => BackupModel.fromJsonString(json),
        throwsA(isA<BackupVersionException>()),
      );
    });
  });

  group('TC-BAK-004 malformed input', () {
    test('not JSON → FormatException', () {
      expect(
        () => BackupModel.fromJsonString('this is not json {'),
        throwsFormatException,
      );
    });

    test('root is a JSON array, not an object → FormatException', () {
      expect(
        () => BackupModel.fromJsonString('[1,2,3]'),
        throwsFormatException,
      );
    });

    test('missing required field (book.title) → FormatException', () {
      const json = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[{"id":1,"totalPages":100,'
          '"createdAt":"2026-06-01T09:00:00.000Z"}],"readingEntries":[]}';
      expect(
        () => BackupModel.fromJsonString(json),
        throwsFormatException,
      );
    });

    test('wrong type for a numeric field → FormatException', () {
      const json = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[{"id":"x","title":"A",'
          '"totalPages":100,"createdAt":"2026-06-01T09:00:00.000Z"}],'
          '"readingEntries":[]}';
      expect(
        () => BackupModel.fromJsonString(json),
        throwsFormatException,
      );
    });

    test('malformed date (not ISO yyyy-MM-dd) → FormatException (review M1)',
        () {
      const json = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[],"readingEntries":'
          '[{"id":1,"bookId":1,"date":"31/05/2026","endPage":60,'
          '"pagesRead":40,"updatedAt":"2026-06-01T09:00:00.000Z"}]}';
      expect(
        () => BackupModel.fromJsonString(json),
        throwsFormatException,
      );
    });

    test('valid ISO date still imports (M1 guard does not reject good data)',
        () {
      const json = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[],"readingEntries":'
          '[{"id":1,"bookId":1,"date":"2026-06-01","endPage":60,'
          '"pagesRead":40,"updatedAt":"2026-06-01T09:00:00.000Z"}]}';
      final model = BackupModel.fromJsonString(json);
      expect(model.readingEntries.single.date, '2026-06-01');
    });

    test('numeric endPage given as JSON number (60.0) still parses', () {
      const json = '{"schemaVersion":1,"exportedAt":'
          '"2026-06-01T09:00:00.000Z","books":[],"readingEntries":'
          '[{"id":1,"bookId":1,"date":"2026-06-01","endPage":60.0,'
          '"pagesRead":40,"updatedAt":"2026-06-01T09:00:00.000Z"}]}';
      final model = BackupModel.fromJsonString(json);
      expect(model.readingEntries.single.endPage, 60);
    });
  });
}
