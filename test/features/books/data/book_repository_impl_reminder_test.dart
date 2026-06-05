// BookRepositoryImpl reminder specs (SP-H4): setReminder persistence + the
// cancel-on-delete wiring (TC-REM-005b / R-4).
//
// Real in-memory Drift for the persistence assertions; a MOCKED ReminderScheduler
// so the delete path's cancel call is verified without the plugin.
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';

import '../../../helpers/db_harness.dart';
import '../../../helpers/mocks.dart';

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late MockReminderScheduler scheduler;
  late BookRepositoryImpl repo;

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    scheduler = MockReminderScheduler();
    when(() => scheduler.cancelBookReminder(any())).thenAnswer((_) async {});
    repo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      scheduler,
      tempBookFileStore(),
    );
  });

  tearDown(() async => db.close());

  group('setReminder', () {
    test('enabling persists reminderEnabled=true and the HH:mm time', () async {
      final id = await seedBook(bookDao);
      final result = await repo.setReminder(id, enabled: true, time: '20:30');
      expect(result.isSuccess, isTrue);

      final row = await bookDao.getById(id);
      expect(row!.reminderEnabled, isTrue);
      expect(row.reminderTime, '20:30');
    });

    test('disabling clears the time (columns never disagree)', () async {
      final id = await seedBook(bookDao);
      await repo.setReminder(id, enabled: true, time: '20:30');

      await repo.setReminder(id, enabled: false);
      final row = await bookDao.getById(id);
      expect(row!.reminderEnabled, isFalse);
      expect(row.reminderTime, isNull);
    });

    test('reminder fields surface on the domain Book via getBook', () async {
      final id = await seedBook(bookDao);
      await repo.setReminder(id, enabled: true, time: '07:15');

      final book = await repo.getBook(id);
      expect(book!.reminderEnabled, isTrue);
      expect(book.reminderTime, '07:15');
    });
  });

  group('getAllReminderBooks', () {
    test('maps every book to the minimal ReminderBook shape', () async {
      final a = await seedBook(bookDao, title: 'A');
      final b = await seedBook(bookDao, title: 'B');
      await repo.setReminder(a, enabled: true, time: '08:00');
      // b left disabled.

      final books = await repo.getAllReminderBooks();
      expect(books, hasLength(2));
      final byId = {for (final x in books) x.id: x};
      expect(byId[a]!.reminderEnabled, isTrue);
      expect(byId[a]!.reminderTime, '08:00');
      expect(byId[b]!.reminderEnabled, isFalse);
      expect(byId[b]!.reminderTime, isNull);
    });
  });

  group('deleteBook (TC-REM-005b cancel-on-delete)', () {
    test('cancels the deleted book reminder', () async {
      final id = await seedBook(bookDao);
      await repo.setReminder(id, enabled: true, time: '20:30');

      final result = await repo.deleteBook(id);
      expect(result.isSuccess, isTrue);
      verify(() => scheduler.cancelBookReminder(id)).called(1);
      // The row is gone.
      expect(await bookDao.getById(id), isNull);
    });

    test('cancels even when the book had no reminder (idempotent)', () async {
      final id = await seedBook(bookDao);
      await repo.deleteBook(id);
      verify(() => scheduler.cancelBookReminder(id)).called(1);
    });
  });
}
