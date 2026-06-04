import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Shows a Material 3 confirmation dialog for a destructive action (e.g.
/// deleting a book) and resolves to the user's choice.
///
/// This is a **helper function, not a widget** — per the SP-02 trim decision
/// (Eng review) there is no bespoke `ConfirmDialog` wrapper; features call
/// this and `await` the result:
///
/// ```dart
/// final ok = await confirmDestructive(
///   context,
///   title: 'Delete book?',
///   message: 'This removes the book and all its reading history.',
/// );
/// if (ok) cubit.delete(book.id);
/// ```
///
/// Returns:
///  * `true`  — the user tapped the destructive [confirmLabel] action
///    (TC-WID-CONF-001).
///  * `false` — the user cancelled, tapped the scrim, or back-dismissed
///    (TC-WID-CONF-002) — so a `false` result must never trigger the action.
///
/// The confirm button is tinted with the theme's `error` color to signal that
/// the action is irreversible.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  String cancelLabel = 'Cancel',
}) async {
  final colorScheme = Theme.of(context).colorScheme;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.cardRadius,
        ),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );

  // A barrier-dismiss or back-button returns null → treat as "do not proceed".
  return confirmed ?? false;
}
