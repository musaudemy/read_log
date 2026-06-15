import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'bookmarks_dao.g.dart';

/// Data-access object for the user [Bookmarks] + [Highlights] tables (Epic C /
/// ADR-C2/C3 — schema v6). One accessor covers both since they are the same
/// feature (the bookmarks sheet lists them together) and share the same FK
/// shape onto `Books`.
///
/// Purely additive over the existing reader DAOs: it reads/writes only the two
/// new content tables and **never** touches `Books.bookmarkOffset` /
/// `Books.confirmedOffset` (AC-C7 — the resume/progress offsets are inviolate;
/// the cascade FK on each table just keeps the rows tidy when a book is deleted).
@DriftAccessor(tables: [Bookmarks, Highlights])
class BookmarksDao extends DatabaseAccessor<AppDatabase>
    with _$BookmarksDaoMixin {
  BookmarksDao(super.db);

  // ---- Bookmarks ------------------------------------------------------------

  /// Reactive list of [book]'s bookmarks, ordered by [Bookmarks.charOffset]
  /// ascending (then [Bookmarks.createdAt] to keep ties stable) — re-emits on
  /// every insert/delete so the sheet + cubit update live.
  Stream<List<BookmarkRow>> watchBookmarksForBook(int bookId) => (select(
        bookmarks,
      )
            ..where((b) => b.bookId.equals(bookId))
            ..orderBy([
              (b) => OrderingTerm(expression: b.charOffset),
              (b) => OrderingTerm(expression: b.createdAt),
            ]))
          .watch();

  /// Inserts a bookmark row, returning its new id.
  Future<int> insertBookmark(BookmarksCompanion values) =>
      into(bookmarks).insert(values);

  /// Deletes exactly the bookmark with [id]; leaves siblings untouched.
  Future<void> deleteBookmark(int id) =>
      (delete(bookmarks)..where((b) => b.id.equals(id))).go();

  // ---- Highlights -----------------------------------------------------------

  /// Reactive list of [book]'s highlights, ordered by [Highlights.startOffset]
  /// ascending (then [Highlights.createdAt] for stable ties).
  Stream<List<HighlightRow>> watchHighlightsForBook(int bookId) => (select(
        highlights,
      )
            ..where((h) => h.bookId.equals(bookId))
            ..orderBy([
              (h) => OrderingTerm(expression: h.startOffset),
              (h) => OrderingTerm(expression: h.createdAt),
            ]))
          .watch();

  /// Inserts a highlight row, returning its new id.
  Future<int> insertHighlight(HighlightsCompanion values) =>
      into(highlights).insert(values);

  /// Deletes exactly the highlight with [id]; leaves siblings untouched.
  Future<void> deleteHighlight(int id) =>
      (delete(highlights)..where((h) => h.id.equals(id))).go();
}
