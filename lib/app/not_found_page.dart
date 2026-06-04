import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/widgets.dart';
import 'router.dart';

/// The 404 / fallback screen shown for an unknown route or a missing record
/// (e.g. editing a book that was deleted) — never a red error screen
/// (TC-WID-ROUTE-002).
///
/// Reuses the design-system [EmptyState] for a friendly message and offers a
/// way back to the home shell.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('not_found_page'),
      appBar: AppBar(title: const Text('Not found')),
      body: EmptyState(
        icon: Icons.signpost_outlined,
        title: 'Page not found',
        subtitle: "This screen doesn't exist (or has moved).",
        actionLabel: 'Go home',
        onAction: () => context.go(Routes.home),
      ),
    );
  }
}
