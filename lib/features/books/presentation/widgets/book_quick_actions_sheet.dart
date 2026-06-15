import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/book.dart';
import '../cubit/bookshelf_cubit.dart';
import 'book_metadata_sheet.dart';
import 'reminder_field.dart';

/// Opens the long-press quick-actions menu for [book] (AC-6A) — a bottom sheet
/// of [ListTile] actions: **Reset progress** · **Mark as finished** · **Edit
/// details** · **Set/clear reminder** · **Delete**. Destructive actions (reset,
/// delete) are gated by [confirmDestructive] (decision 3).
///
/// [cubit] is passed in explicitly (rather than read from `context`) because a
/// modal sheet is pushed with its own context that does **not** sit under the
/// bookshelf page's [BookshelfCubit] provider. The reminder action reuses
/// [ReminderField], which self-provides its `BookReminderCubit` +
/// `ReminderScheduler` from `get_it`, so it needs no provider ancestry.
///
/// The menu dismisses itself before each follow-up (confirm dialog / edit sheet)
/// and runs that follow-up on **[context]** (the still-mounted host), so a
/// confirm/edit never depends on the popped sheet's defunct context.
Future<void> showBookQuickActions(
  BuildContext context,
  Book book,
  BookshelfCubit cubit,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (sheetContext) => BookQuickActionsSheet(
      book: book,
      cubit: cubit,
      hostContext: context,
    ),
  );
}

/// The quick-actions sheet body (AC-6A). Tokens-only; each action is a
/// [ListTile]. Split out (taking [cubit] + [hostContext] explicitly) so it is
/// directly pumpable in a widget test.
class BookQuickActionsSheet extends StatelessWidget {
  const BookQuickActionsSheet({
    required this.book,
    required this.cubit,
    required this.hostContext,
    super.key,
  });

  /// The book the actions operate on.
  final Book book;

  /// The library cubit the write actions delegate to.
  final BookshelfCubit cubit;

  /// The host (page) context — stays mounted after the sheet pops, so confirm
  /// dialogs / follow-up sheets are shown against it.
  final BuildContext hostContext;

  // ---- Action handlers ------------------------------------------------------
  //
  // Each pops the menu via its OWN [sheetContext], then runs the follow-up on
  // [hostContext] (guarded by `mounted`) so the dismissed sheet's context is
  // never reused.

  Future<void> _resetProgress(BuildContext sheetContext) async {
    Navigator.of(sheetContext).pop();
    if (!hostContext.mounted) return;
    // The CEO-4.5 blast-radius copy, verbatim from the reader settings sheet /
    // book detail page (interpolating the title).
    final ok = await confirmDestructive(
      hostContext,
      title: 'Reset reading progress?',
      message: 'This clears all reading history for “${book.title}” and its '
          'past contribution to your stats and streak. You\'ll start this book '
          "from the beginning. This can't be undone.",
      confirmLabel: 'Reset',
    );
    if (ok) await cubit.resetProgress(book.id);
  }

  Future<void> _markFinished(BuildContext sheetContext) async {
    // Non-destructive (decision 3): no confirm — just flag finished.
    Navigator.of(sheetContext).pop();
    await cubit.markFinished(book.id);
  }

  Future<void> _editDetails(BuildContext sheetContext) async {
    Navigator.of(sheetContext).pop();
    if (!hostContext.mounted) return;
    final edit = await showBookMetadataSheet(hostContext, book);
    if (edit == null) return;
    await cubit.updateMetadata(
      book.id,
      title: edit.title,
      author: edit.author,
      seriesName: edit.seriesName,
      seriesIndex: edit.seriesIndex,
    );
  }

  Future<void> _editReminder(BuildContext sheetContext) async {
    Navigator.of(sheetContext).pop();
    if (!hostContext.mounted) return;
    await showModalBottomSheet<void>(
      context: hostContext,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
      ),
      builder: (innerContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.lg + MediaQuery.of(innerContext).viewInsets.bottom,
        ),
        // ReminderField self-provides its BookReminderCubit (permission →
        // persist → schedule/cancel) from get_it — the same wiring the book
        // detail page uses. Set/clear lives entirely inside it.
        child: ReminderField(book: book),
      ),
    );
  }

  Future<void> _delete(BuildContext sheetContext) async {
    Navigator.of(sheetContext).pop();
    if (!hostContext.mounted) return;
    final ok = await confirmDestructive(
      hostContext,
      title: 'Delete “${book.title}”?',
      message: 'This removes the book and all its reading history. '
          'This cannot be undone.',
    );
    if (ok) await cubit.deleteBook(book.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errorColor = theme.colorScheme.error;
    final isFinished = book.finishedAt != null;

    return SafeArea(
      top: false,
      // Scrollable so the action list never overflows a short sheet viewport
      // (small screens / large text scale) — it just scrolls instead.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A compact title header so the user knows which book they
            // long-pressed.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  book.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            ListTile(
              key: const Key('quick_action_reset'),
              leading: const Icon(Icons.restart_alt),
              title: const Text('Reset progress'),
              onTap: () => _resetProgress(context),
            ),
            // "Mark as finished" only makes sense for a not-yet-finished book.
            if (!isFinished)
              ListTile(
                key: const Key('quick_action_finish'),
                leading: const Icon(Icons.check_circle_outline),
                title: const Text('Mark as finished'),
                onTap: () => _markFinished(context),
              ),
            ListTile(
              key: const Key('quick_action_edit'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit details'),
              onTap: () => _editDetails(context),
            ),
            ListTile(
              key: const Key('quick_action_reminder'),
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Set/clear reminder'),
              onTap: () => _editReminder(context),
            ),
            ListTile(
              key: const Key('quick_action_delete'),
              leading: Icon(Icons.delete_outline, color: errorColor),
              title: Text('Delete', style: TextStyle(color: errorColor)),
              onTap: () => _delete(context),
            ),
          ],
        ),
      ),
    );
  }
}
