import 'highlight.dart';
import 'user_bookmark.dart';

/// The bookmarks + highlights persistence contract the reader depends on
/// (Epic C / ADR-C2/C3) — an **interface** only: no Drift / `Companion` types
/// leak into presentation (mirrors `ReaderSettingsStore` / `ReaderControlsStore`;
/// the cubit/page reference this interface, never the impl — enforced by the
/// interface grep, TC-C-GREP-003).
///
/// Backed by `BookmarksDao` in the data layer (rows ↔ [UserBookmark] /
/// [Highlight]). It never touches `Books.bookmarkOffset` / `confirmedOffset`
/// (AC-C7 — the resume/progress offsets are inviolate).
abstract interface class BookmarksRepository {
  /// Reactive list of [bookId]'s bookmarks (ordered by char offset) — re-emits
  /// on every add/delete so the cubit's [ReaderLoaded] surface stays live.
  Stream<List<UserBookmark>> watchBookmarks(int bookId);

  /// Reactive list of [bookId]'s highlights (ordered by start offset).
  Stream<List<Highlight>> watchHighlights(int bookId);

  /// Adds a bookmark at [charOffset] for [bookId] with the auto-label [title]
  /// and creation time [now] (the injected-clock instant).
  Future<void> addBookmark(
    int bookId,
    int charOffset,
    String title,
    DateTime now,
  );

  /// Adds a highlight over `[start, end)` for [bookId] with palette [colorId],
  /// the highlighted [snippet] (for the list label), and creation time [now].
  Future<void> addHighlight(
    int bookId,
    int start,
    int end,
    int colorId,
    String snippet,
    DateTime now,
  );

  /// Deletes the bookmark with [id].
  Future<void> deleteBookmark(int id);

  /// Deletes the highlight with [id].
  Future<void> deleteHighlight(int id);
}
