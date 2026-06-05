import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../cubit/reader_cubit.dart';

/// Opens the full per-book reading-settings sheet (design-spec B.4) over the
/// [cubit]. Edits the **per-book** override; "Use as default for new books"
/// writes the global default. Streams the cubit so toggles reflect live.
Future<void> showReadingSettingsSheet(
  BuildContext context,
  ReaderCubit cubit,
  ReaderLoaded initial,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (sheetContext) => BlocProvider.value(
      value: cubit,
      child: const _ReadingSettingsSheet(),
    ),
  );
}

/// Confirms then runs the destructive **reset reading progress** action
/// (design-spec D.1 / CEO ruling 4.5). Uses `confirmDestructive(...)` verbatim
/// with the mandated blast-radius copy (interpolating the book [title]); on
/// confirm, calls [ReaderCubit.resetProgress] (transactional — AC-R15). A
/// scrim/back dismiss is a no-op (the helper's contract).
Future<void> _confirmReset(
  BuildContext context,
  ReaderCubit cubit,
  String title,
) async {
  final ok = await confirmDestructive(
    context,
    title: 'Reset reading progress?',
    message: 'This clears all reading history for "$title" and its past '
        'contribution to your stats and streak. You\'ll start this book from '
        "the beginning. This can't be undone.",
    confirmLabel: 'Reset',
    cancelLabel: 'Cancel',
  );
  if (ok) await cubit.resetProgress();
}

class _ReadingSettingsSheet extends StatelessWidget {
  const _ReadingSettingsSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<ReaderCubit, ReaderState>(
      builder: (context, state) {
        if (state is! ReaderLoaded) return const SizedBox.shrink();
        final cubit = context.read<ReaderCubit>();
        final settings = state.settings;

        // Scrollable so the full controls list (incl. the reset row) never
        // overflows on a short screen / large text scale — the sheet grows then
        // scrolls instead of clipping.
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reading settings',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.lg),
              // Theme (palette) row.
              Text('Theme', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.sm),
              SegmentedButton<ReadingPalette>(
                key: const Key('reader_settings_palette'),
                segments: const [
                  ButtonSegment(
                    value: ReadingPalette.paper,
                    label: Text('Paper'),
                  ),
                  ButtonSegment(
                    value: ReadingPalette.sepia,
                    label: Text('Sepia'),
                  ),
                  ButtonSegment(
                    value: ReadingPalette.night,
                    label: Text('Night'),
                  ),
                ],
                selected: {settings.palette},
                onSelectionChanged: (s) => cubit.setPalette(s.first),
              ),
              const SizedBox(height: AppSpacing.lg),
              // Font family row.
              Text('Font', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.sm),
              SegmentedButton<ReadingFontFamily>(
                key: const Key('reader_settings_family'),
                segments: const [
                  ButtonSegment(
                    value: ReadingFontFamily.serif,
                    label: Text('Serif'),
                  ),
                  ButtonSegment(
                    value: ReadingFontFamily.sans,
                    label: Text('Sans'),
                  ),
                ],
                selected: {settings.fontFamily},
                onSelectionChanged: (s) => cubit.setFontFamily(s.first),
              ),
              const SizedBox(height: AppSpacing.lg),
              // Size stepper.
              Text('Size', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.text_decrease),
                    onPressed: ReadingTokens.isMinStep(settings.fontSizeStep)
                        ? null
                        : cubit.decreaseFontSize,
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final step in ReadingTokens.orderedSteps)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                            ),
                            child: GestureDetector(
                              onTap: () => cubit.setFontSizeStep(step),
                              child: Icon(
                                step == settings.fontSizeStep
                                    ? Icons.circle
                                    : Icons.circle_outlined,
                                size: AppSpacing.md,
                                color: step == settings.fontSizeStep
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.text_increase),
                    onPressed: ReadingTokens.isMaxStep(settings.fontSizeStep)
                        ? null
                        : cubit.increaseFontSize,
                  ),
                ],
              ),
              // Orientation lock.
              SwitchListTile(
                key: const Key('reader_settings_orientation'),
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.screen_lock_rotation),
                title: const Text('Lock orientation'),
                value: settings.orientationLock,
                onChanged: (_) => cubit.toggleOrientationLock(),
              ),
              const Divider(),
              // Reset reading progress — the deliberate re-read escape hatch,
              // gated by confirmDestructive with the CEO-4.5 blast-radius copy
              // (design-spec D.1 / AC-R15).
              ListTile(
                key: const Key('reader_settings_reset'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.restart_alt,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  'Reset reading progress',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                onTap: () => _confirmReset(context, cubit, state.book.title),
              ),
              const Divider(),
              // Use-as-default affordance (writes the global row).
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('reader_settings_use_default'),
                  onPressed: cubit.saveAsGlobalDefault,
                  child: const Text('Use as default for new books'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
