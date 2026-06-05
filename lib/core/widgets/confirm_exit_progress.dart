import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// The user's choice in the on-exit progress dialog (design-spec D.2).
enum ExitProgressChoice {
  /// Keep the **confirmed** (already-read) page — the safe, up-only default.
  keep,

  /// Save the **further** (skimmed-ahead) page the user scrolled to.
  save,
}

/// Shows the conditional **on-exit Save/Keep dialog** (AC-R14 / design-spec
/// D.2) and resolves to the user's [ExitProgressChoice].
///
/// Shown by the reader **only when the user skimmed *ahead*** of confirmed
/// progress (bookmark page > confirmed page) and stopped — otherwise the reader
/// commits silently (no nag). It is a **neutral** M3 `AlertDialog` (NOT
/// destructive, so no error tint — this is not [confirmDestructive]'s family),
/// with the non-default emphasis on **Keep**:
///
///  * **"Keep p.[keepPage]"** is a `TextButton`, **autofocused / the default
///    action**. Back-button and scrim-dismiss both resolve to
///    [ExitProgressChoice.keep] — because progress is monotonic up-only
///    (ADR-3 / AC-R11), keeping never loses real reading.
///  * **"Save p.[savePage]"** is a `FilledButton` (brand `primary`) — the
///    affirmative opt-in to count the skim.
///
/// [savePage] / [keepPage] are 1-based display pages (X = furthest scrolled,
/// Y = confirmed). Returns [ExitProgressChoice.keep] on dismiss.
Future<ExitProgressChoice> confirmExitProgress(
  BuildContext context, {
  required int savePage,
  required int keepPage,
}) async {
  final choice = await showDialog<ExitProgressChoice>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.cardRadius),
        title: const Text('Update your progress?'),
        content: Text(
          'You scrolled ahead to page $savePage but your confirmed reading '
          'is page $keepPage. Save the further page, or keep page $keepPage?',
        ),
        actions: [
          // Keep = the autofocused default; a safe up-only choice.
          TextButton(
            key: const Key('exit_progress_keep'),
            autofocus: true,
            onPressed: () =>
                Navigator.of(dialogContext).pop(ExitProgressChoice.keep),
            child: Text('Keep p.$keepPage'),
          ),
          FilledButton(
            key: const Key('exit_progress_save'),
            onPressed: () =>
                Navigator.of(dialogContext).pop(ExitProgressChoice.save),
            child: Text('Save p.$savePage'),
          ),
        ],
      );
    },
  );

  // Back-button / scrim dismiss (null) ⇒ Keep, the safe default (AC-R14).
  return choice ?? ExitProgressChoice.keep;
}
