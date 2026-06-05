import 'package:equatable/equatable.dart';

/// The minimal book identity the reader needs to open a book — title/author for
/// the overlay top bar, the relative `filePath` to load, `totalChars` for the
/// synthetic-page mapping, and the restore [bookmarkOffset] (ADR-4 / C4).
///
/// A framework-free value (no Drift) the [ReaderRepository] maps a `BookRow`
/// onto, so the reader presentation never sees a storage type (AC-R19).
class ReaderBook extends Equatable {
  const ReaderBook({
    required this.id,
    required this.title,
    required this.author,
    required this.filePath,
    required this.totalChars,
    required this.bookmarkOffset,
    this.confirmedOffset = 0,
  });

  /// Surrogate book id.
  final int id;

  /// Book title (overlay top-bar title).
  final String title;

  /// Author (overlay top-bar subtitle); may be empty.
  final String author;

  /// Relative path under `<appDocs>/books/` to the imported `.fb2`, or `null`
  /// for a legacy book with no backing file (the reader shows a missing-file
  /// error in that case).
  final String? filePath;

  /// Total readable character count (input to the synthetic-page engine).
  final int totalChars;

  /// The resume bookmark as a char offset — where to restore the scroll on open
  /// (design-spec / micro-plan: bookmark restore on open).
  final int bookmarkOffset;

  /// The persisted **confirmed** reading progress as a char offset (ADR-3 /
  /// sp-r7): the furthest *read* position that drives stats. Seeds the reader's
  /// `ReadingTracker` on open so re-reading earlier pages can never lower it
  /// (monotonic up-only — AC-R11). Defaults 0 (a fresh / legacy book).
  final int confirmedOffset;

  @override
  List<Object?> get props => [
        id,
        title,
        author,
        filePath,
        totalChars,
        bookmarkOffset,
        confirmedOffset,
      ];
}
