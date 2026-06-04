import 'package:equatable/equatable.dart';

/// A single day's reading record for a book — the framework-free domain view
/// of a `ReadingEntries` row, consumed by the book-detail "recent entries"
/// list (SP-05).
///
/// It carries only what the UI shows; the heavy aggregation (period SUMs,
/// streak) stays in the statistics layer. `pagesRead` is the pre-computed
/// non-negative day delta (`ProgressEngine.pagesReadForDay`) — the widget never
/// recomputes it.
class BookReadingEntry extends Equatable {
  const BookReadingEntry({
    required this.date,
    required this.endPage,
    required this.pagesRead,
  });

  /// The civil date of this entry (local midnight), parsed from the stored
  /// ISO `yyyy-MM-dd` string.
  final DateTime date;

  /// The page reached as of that day's latest update.
  final int endPage;

  /// Pages read that day (the stored non-negative delta).
  final int pagesRead;

  @override
  List<Object?> get props => [date, endPage, pagesRead];
}
