import 'package:equatable/equatable.dart';

import '../../../core/progress/progress_engine.dart';

/// A book the user is tracking — the framework-free domain entity the UI and
/// cubits consume (repositories map Drift `BookRow`s to this).
///
/// Derived progress getters delegate to `ProgressEngine` so the clamp /
/// zero-guard math has a single source of truth (AC-NF5).
class Book extends Equatable {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.totalPages,
    required this.startPage,
    required this.currentPage,
    required this.createdAt,
    this.finishedAt,
    this.reminderEnabled = false,
    this.reminderTime,
    this.uuid,
    this.format = 'fb2',
    this.filePath,
    this.fileHash,
    this.totalChars = 0,
    this.seriesName,
    this.seriesIndex,
    this.bookmarkOffset = 0,
    this.confirmedOffset = 0,
  });

  /// Persistent id. `0` is allowed for an unsaved draft.
  final int id;

  final String title;
  final String author;

  /// Total pages (> 0 for a valid book; enforced at the form layer).
  final int totalPages;

  /// Baseline page the reader started from (never counted as read).
  final int startPage;

  /// Current page reached. INVARIANT: `max(startPage, latest entry endPage)`.
  final int currentPage;

  final DateTime createdAt;

  /// When the book was finished, or `null` while active.
  final DateTime? finishedAt;

  /// Whether a daily "log your progress" reminder is scheduled for this book
  /// (SP-H4). The reminder itself lives in the OS via `ReminderScheduler`; this
  /// is the persisted intent that survives reschedule-on-start/boot.
  final bool reminderEnabled;

  /// The reminder fire time as canonical zero-padded 24-hour `HH:mm` local, or
  /// `null` when [reminderEnabled] is false.
  final String? reminderTime;

  // ---- FB2 reader / library (v3) -------------------------------------------

  /// Client-generated UUID v4 sync identity (ADR-7). The cover store keys its
  /// cache by this so a cover survives a row-id change (backup/restore). `null`
  /// only for a hand-built draft / a legacy row not yet backfilled.
  final String? uuid;

  /// Source format: `'fb2'` for an imported FB2 book, `'legacy'` for a pre-v3
  /// manual book kept read-only (no backing file). Drives the missing-file vs
  /// legacy distinction on the library card.
  final String format;

  /// Relative path (under `<appDocs>/books/`) to the imported `.fb2` file, or
  /// `null` for a legacy book with no backing file.
  final String? filePath;

  /// sha256 content hash of the imported file (the dedupe key), or `null`.
  final String? fileHash;

  /// Total character count of the parsed FB2 body (the synthetic-page unit).
  final int totalChars;

  /// FB2 `<sequence name=…>`, or `null` when the book is not part of a series.
  final String? seriesName;

  /// FB2 `<sequence number=…>` (kept as TEXT to preserve odd values), or `null`.
  final String? seriesIndex;

  /// Resume bookmark as a CHAR OFFSET (ADR-4): the reopen-here position.
  final int bookmarkOffset;

  /// Confirmed reading progress as a CHAR OFFSET (ADR-3): the furthest *read*
  /// position that drives the 3-shelf derivation and stats. Monotonic up-only.
  final int confirmedOffset;

  /// Whether this is an FB2 book with a backing file (vs a legacy manual row).
  bool get isFb2 => format == 'fb2' && filePath != null;

  /// Whether this is a pre-v3 legacy manual book (no FB2 file to open/read).
  bool get isLegacy => format != 'fb2' || filePath == null;

  /// Whether the book has been *started* (the reader has confirmed any reading,
  /// or a legacy book advanced past its baseline). Drives the Reading shelf.
  bool get isStarted => confirmedOffset > 0 || currentPage > startPage;

  /// Reading progress as a fraction `[0.0, 1.0]` for the progress bar.
  double get progressFraction =>
      ProgressEngine.progressFraction(currentPage, totalPages);

  /// Reading progress as an integer percent `[0, 100]` for labels.
  int get progressPercent =>
      ProgressEngine.progressPercent(currentPage, totalPages);

  /// Whether the book is finished by the page rule (`currentPage >=
  /// totalPages`, `totalPages > 0`). Mirrors the persisted `finishedAt`.
  bool get isFinished => ProgressEngine.isFinished(currentPage, totalPages);

  /// A copy with selected fields replaced (`finishedAt` cannot be cleared via
  /// this helper — the repository owns set/clear transactionally).
  ///
  /// [reminderTime] is nullable, so pass [clearReminderTime]`: true` to set it
  /// back to `null` (disabling); a `null` [reminderTime] argument alone keeps
  /// the current value (the usual copyWith convention).
  Book copyWith({
    int? id,
    String? title,
    String? author,
    int? totalPages,
    int? startPage,
    int? currentPage,
    DateTime? createdAt,
    DateTime? finishedAt,
    bool? reminderEnabled,
    String? reminderTime,
    bool clearReminderTime = false,
    String? uuid,
    String? format,
    String? filePath,
    String? fileHash,
    int? totalChars,
    String? seriesName,
    String? seriesIndex,
    int? bookmarkOffset,
    int? confirmedOffset,
  }) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        totalPages: totalPages ?? this.totalPages,
        startPage: startPage ?? this.startPage,
        currentPage: currentPage ?? this.currentPage,
        createdAt: createdAt ?? this.createdAt,
        finishedAt: finishedAt ?? this.finishedAt,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderTime:
            clearReminderTime ? null : (reminderTime ?? this.reminderTime),
        uuid: uuid ?? this.uuid,
        format: format ?? this.format,
        filePath: filePath ?? this.filePath,
        fileHash: fileHash ?? this.fileHash,
        totalChars: totalChars ?? this.totalChars,
        seriesName: seriesName ?? this.seriesName,
        seriesIndex: seriesIndex ?? this.seriesIndex,
        bookmarkOffset: bookmarkOffset ?? this.bookmarkOffset,
        confirmedOffset: confirmedOffset ?? this.confirmedOffset,
      );

  @override
  List<Object?> get props => [
        id,
        title,
        author,
        totalPages,
        startPage,
        currentPage,
        createdAt,
        finishedAt,
        reminderEnabled,
        reminderTime,
        uuid,
        format,
        filePath,
        fileHash,
        totalChars,
        seriesName,
        seriesIndex,
        bookmarkOffset,
        confirmedOffset,
      ];
}
