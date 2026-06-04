part of 'book_reminder_cubit.dart';

/// The transient outcome of the last reminder action — drives a one-off hint,
/// separate from the durable `enabled`/`time` the controls render from.
enum BookReminderStatus {
  /// Nothing to flag (initial, or a successful enable/disable/retime).
  idle,

  /// The OS notification permission was refused — the switch stays off and the
  /// page shows an "enable in system settings" hint (TC-HBLOC-REM-002/003).
  permissionDenied,

  /// Persisting the reminder failed — show the [BookReminderState.errorMessage].
  error,
}

/// State for [BookReminderCubit]: the current reminder intent plus the last
/// action's [status]. [Equatable] for buildWhen/listenWhen (AC-NF3).
class BookReminderState extends Equatable {
  const BookReminderState({
    required this.enabled,
    required this.time,
    this.status = BookReminderStatus.idle,
    this.errorMessage,
  });

  /// Seeds from a book's persisted reminder fields (SP-H4 columns).
  factory BookReminderState.initial(Book book) => BookReminderState(
        enabled: book.reminderEnabled,
        time: book.reminderTime,
      );

  /// Whether the reminder is currently on.
  final bool enabled;

  /// The canonical `HH:mm` fire time, or `null` when off (or not yet chosen).
  final String? time;

  /// The last action's transient status.
  final BookReminderStatus status;

  /// A human-readable message when [status] is [BookReminderStatus.error].
  final String? errorMessage;

  /// Copy with selected fields replaced. Pass [clearTime]`: true` to reset
  /// [time] to `null` (disabling); the nullable [time] arg alone keeps it.
  BookReminderState copyWith({
    bool? enabled,
    String? time,
    bool clearTime = false,
    BookReminderStatus? status,
    String? errorMessage,
  }) =>
      BookReminderState(
        enabled: enabled ?? this.enabled,
        time: clearTime ? null : (time ?? this.time),
        status: status ?? this.status,
        errorMessage: errorMessage ?? this.errorMessage,
      );

  @override
  List<Object?> get props => [enabled, time, status, errorMessage];
}
