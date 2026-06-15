import '../../../core/database/app_database.dart';
import '../../../core/database/daos/bookmarks_dao.dart';
import '../domain/bookmarks_repository.dart';
import '../domain/highlight.dart';
import '../domain/user_bookmark.dart';

/// [BookmarksRepository] backed by the [BookmarksDao] (Epic C / ADR-C2/C3).
///
/// The only place Drift (`BookmarkRow`/`HighlightRow`/`Companion`) meets the
/// domain [UserBookmark] / [Highlight] — it maps rows ↔ value objects so the
/// cubit (and `domain`) never see a storage type (mirrors `ReaderSettingsStoreImpl`
/// / `ReaderControlsStoreImpl`). It writes ONLY the bookmarks/highlights tables —
/// never `Books.*` (AC-C7).
class BookmarksRepositoryImpl implements BookmarksRepository {
  BookmarksRepositoryImpl(this._dao);

  final BookmarksDao _dao;

  @override
  Stream<List<UserBookmark>> watchBookmarks(int bookId) =>
      _dao.watchBookmarksForBook(bookId).map(
            (rows) => rows.map(_toBookmark).toList(growable: false),
          );

  @override
  Stream<List<Highlight>> watchHighlights(int bookId) =>
      _dao.watchHighlightsForBook(bookId).map(
            (rows) => rows.map(_toHighlight).toList(growable: false),
          );

  @override
  Future<void> addBookmark(
    int bookId,
    int charOffset,
    String title,
    DateTime now,
  ) =>
      _dao.insertBookmark(
        BookmarksCompanion.insert(
          bookId: bookId,
          charOffset: charOffset,
          title: title,
          createdAt: now,
        ),
      );

  @override
  Future<void> addHighlight(
    int bookId,
    int start,
    int end,
    int colorId,
    String snippet,
    DateTime now,
  ) =>
      _dao.insertHighlight(
        HighlightsCompanion.insert(
          bookId: bookId,
          startOffset: start,
          endOffset: end,
          colorId: colorId,
          snippet: snippet,
          createdAt: now,
        ),
      );

  @override
  Future<void> deleteBookmark(int id) => _dao.deleteBookmark(id);

  @override
  Future<void> deleteHighlight(int id) => _dao.deleteHighlight(id);

  UserBookmark _toBookmark(BookmarkRow row) => UserBookmark(
        id: row.id,
        bookId: row.bookId,
        charOffset: row.charOffset,
        title: row.title,
        createdAt: row.createdAt,
      );

  Highlight _toHighlight(HighlightRow row) => Highlight(
        id: row.id,
        bookId: row.bookId,
        startOffset: row.startOffset,
        endOffset: row.endOffset,
        colorId: row.colorId,
        snippet: row.snippet,
        createdAt: row.createdAt,
      );
}
