import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import 'cubit/backup_cubit.dart';

/// The Settings screen, hosting the working **Backup** section (SP-10 / AC-19):
/// Export (save + share via the OS sheet) and Import (pick a file →
/// confirm-replace → transactional restore).
///
/// This is the page entry point: it provides a fresh [BackupCubit] (get_it
/// factory) and delegates the UI to [_SettingsView], following the
/// page/screen split used elsewhere.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<BackupCubit>(
      create: (_) => getIt<BackupCubit>(),
      child: const _SettingsView(),
    );
  }
}

class _SettingsView extends StatelessWidget {
  const _SettingsView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      key: const Key('settings_page'),
      appBar: AppBar(title: const Text('Settings')),
      // A listener (not a builder) for the whole body: success/error are shown
      // as snackbars; the tiles themselves react to `isWorking` via a small
      // builder so they disable + show a spinner during an action.
      body: BlocListener<BackupCubit, BackupState>(
        listenWhen: (prev, next) =>
            next is BackupSuccess || next is BackupError,
        listener: _onStateChanged,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            _SectionHeader(label: 'Backup', theme: theme),
            BlocBuilder<BackupCubit, BackupState>(
              builder: (context, state) {
                final busy = state.isWorking;
                return Column(
                  children: [
                    ListTile(
                      key: const Key('settings_export_tile'),
                      // `export_btn` matches the integration golden flow selector.
                      leading: const Icon(Icons.upload_file_outlined),
                      title: const Text('Export data'),
                      subtitle: const Text(
                        'Save all your books and reading as a file you can keep '
                        'or share.',
                      ),
                      trailing: busy
                          ? const _TileSpinner(key: Key('export_btn'))
                          : const Icon(
                              Icons.chevron_right,
                              key: Key('export_btn'),
                            ),
                      enabled: !busy,
                      onTap: busy
                          ? null
                          : () => context.read<BackupCubit>().exportAndShare(),
                    ),
                    ListTile(
                      key: const Key('settings_import_tile'),
                      leading: const Icon(Icons.download_outlined),
                      title: const Text('Import data'),
                      subtitle: const Text(
                        'Restore from a backup file. This replaces everything '
                        'currently on this device.',
                      ),
                      trailing: busy
                          ? const _TileSpinner(key: Key('import_btn'))
                          : const Icon(
                              Icons.chevron_right,
                              key: Key('import_btn'),
                            ),
                      enabled: !busy,
                      onTap: busy ? null : () => _pickAndImport(context),
                    ),
                  ],
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Text(
                'Your data is stored on this device only. Export regularly so a '
                'reinstall or lost phone never loses your reading history.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Shows the result of an export/import as a snackbar, then clears transient
  /// state so the tiles return to idle.
  void _onStateChanged(BuildContext context, BackupState state) {
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    final colors = Theme.of(context).colorScheme;
    switch (state) {
      case BackupSuccess(:final message):
        messenger.showSnackBar(SnackBar(content: Text(message)));
      case BackupError(:final message):
        messenger.showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: colors.errorContainer,
          ),
        );
      case BackupIdle():
      case BackupWorking():
        break;
    }
    context.read<BackupCubit>().reset();
  }

  /// Picks a JSON backup, confirms the destructive replace, then imports it.
  ///
  /// The confirm dialog ([confirmDestructive]) guards the wipe-and-replace; a
  /// `false`/dismiss never imports. Reads happen on a `BuildContext`-free path
  /// after each `await` is guarded by `context.mounted`.
  Future<void> _pickAndImport(BuildContext context) async {
    final cubit = context.read<BackupCubit>();

    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    final path = picked?.files.single.path;
    final bytes = picked?.files.single.bytes;
    if (picked == null || (path == null && bytes == null)) {
      return; // user cancelled
    }
    if (!context.mounted) return;

    final ok = await confirmDestructive(
      context,
      title: 'Replace all data?',
      message: 'Importing this backup will delete the books and reading '
          'history currently on this device and replace them with the file. '
          'This cannot be undone.',
      confirmLabel: 'Replace',
    );
    if (!ok) return;

    // Prefer in-memory bytes (works on every platform); fall back to the path.
    // Decode as UTF-8 so multi-byte titles/authors survive the round-trip.
    final json =
        bytes != null ? utf8.decode(bytes) : await File(path!).readAsString();
    await cubit.importReplace(json);
  }
}

/// A small inline progress indicator sized to sit in a [ListTile] trailing slot.
class _TileSpinner extends StatelessWidget {
  const _TileSpinner({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
}

/// A small muted section title for a settings group.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, required this.theme});

  final String label;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
