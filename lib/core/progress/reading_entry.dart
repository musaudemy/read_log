import 'package:equatable/equatable.dart';

/// A framework-free value object for one book's reading on one civil day.
///
/// One [ReadingEntry] corresponds to one `(bookId, date)` row in the
/// `ReadingEntries` table (UNIQUE(bookId, date)). It lives in `core/` so it can
/// be shared by the data layer, statistics, and backup without any Flutter or
/// Drift dependency. [date] carries a civil date (local midnight); persistence
/// stores it as ISO `yyyy-MM-dd` TEXT via `civilDate`.
class ReadingEntry extends Equatable {
  const ReadingEntry({
    required this.bookId,
    required this.date,
    required this.endPage,
    required this.pagesRead,
  });

  /// FK to the owning book.
  final int bookId;

  /// The civil date (local midnight) this entry is for.
  final DateTime date;

  /// The current page reached as of that day's latest update.
  final int endPage;

  /// Pages read that day: the non-negative `endPage - baseline` delta computed
  /// by `ProgressEngine.pagesReadForDay`.
  final int pagesRead;

  @override
  List<Object?> get props => [bookId, date, endPage, pagesRead];
}
