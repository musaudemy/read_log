// Canonical Book fixtures (test-specs §1.6) — realistic data, no foo/bar.
//
// Shared by the books cubit + widget tests so every spec exercises the same
// realistic shapes. `ANCHOR_TODAY` is the default injected "today".
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_reading_entry.dart';

/// Default injected "today" — Monday, 2026-06-01, 09:00 local.
final DateTime anchorToday = DateTime(2026, 6, 1, 9);

/// "Dune" — Frank Herbert, 412 pages, started at 0.
Book bookDune({
  int id = 1,
  int currentPage = 0,
  DateTime? finishedAt,
}) =>
    Book(
      id: id,
      title: 'Dune',
      author: 'Frank Herbert',
      totalPages: 412,
      startPage: 0,
      currentPage: currentPage,
      createdAt: anchorToday,
      finishedAt: finishedAt,
    );

/// "Sapiens" — Yuval Noah Harari, 443 pages, started at 0.
Book bookSapiens({int id = 2, int currentPage = 0}) => Book(
      id: id,
      title: 'Sapiens',
      author: 'Yuval Noah Harari',
      totalPages: 443,
      startPage: 0,
      currentPage: currentPage,
      createdAt: anchorToday,
    );

/// "The Pragmatic Programmer" — started partway at page 20, total 352.
/// The canonical book for update-page specs (start 20 / total 300 variant in
/// the cubit specs is produced by [bookMidStarted300]).
Book bookMidStarted({int id = 3, int currentPage = 20}) => Book(
      id: id,
      title: 'The Pragmatic Programmer',
      author: 'Hunt & Thomas',
      totalPages: 352,
      startPage: 20,
      currentPage: currentPage,
      createdAt: anchorToday,
    );

/// The progress-update spec's book: start 20, total 300 (TC-BLOC-UPD-*).
Book bookMidStarted300({
  int id = 3,
  int currentPage = 20,
  DateTime? finishedAt,
}) =>
    Book(
      id: id,
      title: 'The Pragmatic Programmer',
      author: 'Hunt & Thomas',
      totalPages: 300,
      startPage: 20,
      currentPage: currentPage,
      createdAt: anchorToday,
      finishedAt: finishedAt,
    );

/// "Animal Farm" — George Orwell, 112 pages, started at 0. Used as the
/// short/finished book in sectioning specs.
Book bookAnimalFarm({
  int id = 4,
  int currentPage = 112,
  DateTime? finishedAt,
}) =>
    Book(
      id: id,
      title: 'Animal Farm',
      author: 'George Orwell',
      totalPages: 112,
      startPage: 0,
      currentPage: currentPage,
      createdAt: anchorToday,
      finishedAt: finishedAt ?? anchorToday,
    );

/// A reading entry fixture for the detail "recent entries" list.
BookReadingEntry entry({
  DateTime? date,
  int endPage = 60,
  int pagesRead = 40,
}) =>
    BookReadingEntry(
      date: date ?? anchorToday,
      endPage: endPage,
      pagesRead: pagesRead,
    );
