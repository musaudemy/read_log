import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A centered, friendly placeholder for an empty or first-run screen:
/// an [icon], a [title], a supporting [subtitle], and an optional call to
/// action ([actionLabel] + [onAction]).
///
/// Designed so every screen has an intentional zero state (AC-04 / SP-07).
/// The named constructors carry the **approved first-run copy** so features
/// don't re-invent strings (TC-WID-EMPTY-002):
///
///  * [EmptyState.books] → title *"Add your first book"*.
///  * [EmptyState.stats] → title *"Log some pages to see your stats."*
///
/// ```dart
/// EmptyState.books(onAction: () => context.go('/book/new'))
/// ```
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    super.key,
  }) : assert(
          (actionLabel == null) == (onAction == null),
          'Provide both actionLabel and onAction, or neither.',
        );

  /// First-run state for the Books screen.
  ///
  /// Copy: *"Add your first book"* / *"Track your reading progress, one page
  /// at a time."* with an "Add book" CTA when [onAction] is supplied.
  factory EmptyState.books({Key? key, VoidCallback? onAction}) {
    return EmptyState(
      key: key,
      icon: Icons.menu_book_outlined,
      title: 'Add your first book',
      subtitle: 'Track your reading progress, one page at a time.',
      actionLabel: onAction == null ? null : 'Add book',
      onAction: onAction,
    );
  }

  /// First-run / empty state for the Statistics screen.
  ///
  /// Copy: *"Log some pages to see your stats."* — no CTA (the user acts on
  /// the Books tab).
  factory EmptyState.stats({Key? key}) {
    return const EmptyState(
      icon: Icons.insights_outlined,
      title: 'Log some pages to see your stats.',
      subtitle: 'Your daily, weekly, and monthly reading will appear here.',
    );
  }

  /// The leading illustration glyph.
  final IconData icon;

  /// The primary message.
  final String title;

  /// Optional supporting line beneath [title].
  final String? subtitle;

  /// Optional CTA label. Must be paired with [onAction].
  final String? actionLabel;

  /// Optional CTA callback. Must be paired with [actionLabel].
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAction = actionLabel != null && onAction != null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 56,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (hasAction) ...[
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
