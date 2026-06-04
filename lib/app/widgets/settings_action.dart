import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The app-bar action that opens `/settings`, shared by both tabs' app bars so
/// Settings is reachable consistently across the shell (SP-07).
class SettingsAction extends StatelessWidget {
  const SettingsAction({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('settings_action'),
      tooltip: 'Settings',
      icon: const Icon(Icons.settings_outlined),
      onPressed: () => context.push('/settings'),
    );
  }
}
