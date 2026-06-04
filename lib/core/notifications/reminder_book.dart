/// The minimal book shape [ReminderScheduler.rescheduleAll] needs to (re)arm
/// reminders, kept in `core/` so the notifications layer does not depend on the
/// books **feature** domain (clean layering — `core` knows nothing of features).
///
/// The books feature adapts its `Book` to this when calling `rescheduleAll`
/// (app start / post-import). Only the four fields the scheduler reads are here.
class ReminderBook {
  const ReminderBook({
    required this.id,
    required this.title,
    required this.reminderEnabled,
    required this.reminderTime,
  });

  /// The book id — drives the stable notification id ([ReminderScheduler.idForBook]).
  final int id;

  /// Shown as the notification title.
  final String title;

  /// Whether a daily reminder should be scheduled for this book.
  final bool reminderEnabled;

  /// The canonical `HH:mm` fire time, or `null` when [reminderEnabled] is false.
  final String? reminderTime;
}
