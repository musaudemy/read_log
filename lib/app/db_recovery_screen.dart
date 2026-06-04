import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// The recovery screen shown when the local database cannot be opened on launch
/// (`DatabaseOpenException`) — so a corrupt/unopenable DB degrades to a calm,
/// informative screen instead of a silent crash (AC-18 / F4 / TC-WID-SHELL-003).
///
/// It explains the problem in plain language and offers a **Retry** (re-attempt
/// the open — transient issues like a locked file may have cleared) plus a short
/// note on what to do if it persists. It is intentionally self-contained (no DI,
/// no cubits) because it renders precisely when the data layer is unavailable.
///
/// `main.dart` hosts it inside a themed [MaterialApp] when bootstrap throws.
class DbRecoveryScreen extends StatelessWidget {
  const DbRecoveryScreen({
    required this.message,
    this.onRetry,
    super.key,
  });

  /// The friendly, user-facing reason (from `DatabaseOpenException.message`).
  final String message;

  /// Re-attempt opening the database. When null, the Retry button is hidden
  /// (e.g. a context where retrying isn't wired).
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      key: const Key('db_recovery_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 56,
                  color: colorScheme.error,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  "Couldn't open your data",
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'You can try again. If this keeps happening, reinstalling the '
                  'app will start a fresh library.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  FilledButton.icon(
                    key: const Key('db_recovery_retry'),
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
