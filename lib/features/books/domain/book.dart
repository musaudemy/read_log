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
      ];
}
