import 'package:equatable/equatable.dart';

/// A user-created **navigation bookmark** (Epic C / ADR-C3): a place in a book
/// the reader marked to return to.
///
/// Named `UserBookmark` — **never** `Bookmark` — so it can never be conflated
/// with `Books.bookmarkOffset` (the single resume position). A framework-free
/// value object (no Flutter/Drift) the `BookmarksRepository` maps a Drift
/// `BookmarkRow` onto, so the reader presentation never sees a storage type.
///
/// Fully SEPARATE from the resume/confirmed offsets: bookmarks are a distinct
/// table and jumping to one is navigation only — it never advances progress
/// (AC-C7).
class UserBookmark extends Equatable {
  const UserBookmark({
    required this.id,
    required this.bookId,
    required this.charOffset,
    required this.title,
    required this.createdAt,
  });

  /// Surrogate row id (the delete key).
  final int id;

  /// The owning book id.
  final int bookId;

  /// The global char offset this bookmark marks — the jump target (ADR-C2).
  final int charOffset;

  /// The auto-label shown in the bookmarks sheet ("Page N" for a page bookmark,
  /// the selected snippet for a selection bookmark — ADR-C4, no typed notes v1).
  final String title;

  /// When the bookmark was created (drives list display).
  final DateTime createdAt;

  @override
  List<Object?> get props => [id, bookId, charOffset, title, createdAt];
}
