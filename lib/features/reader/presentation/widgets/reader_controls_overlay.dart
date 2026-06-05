import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../cubit/reader_cubit.dart';
import 'reading_settings_sheet.dart';
import 'reader_toc_sheet.dart';

/// The tap-to-reveal controls overlay (design-spec B.2 / B.3; AC-R9).
///
/// Two pinned `Material` strips on the app `ColorScheme` (chrome, not the
/// reading canvas): a TOP bar (back / title / settings) and a BOTTOM bar
/// (read-only progress row + the six quick actions: day↔night, A−, A+,
/// serif↔sans, TOC, orientation lock). Each quick action calls a [ReaderCubit]
/// mutator; all are tokens-only and ≥ 48dp tap targets.
class ReaderControlsOverlay extends StatelessWidget {
  const ReaderControlsOverlay({
    required this.state,
    required this.cubit,
    required this.onBack,
    super.key,
  });

  /// The current loaded reader state (title, progress, settings).
  final ReaderLoaded state;

  /// The cubit the actions drive.
  final ReaderCubit cubit;

  /// Exit action (the route pop, which also flushes the bookmark / r7 commit).
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopBar(
          title: state.book.title,
          author: state.book.author,
          cubit: cubit,
          state: state,
          onBack: onBack,
        ),
        const Spacer(),
        _BottomBar(state: state, cubit: cubit),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.author,
    required this.cubit,
    required this.state,
    required this.onBack,
  });

  final String title;
  final String author;
  final ReaderCubit cubit;
  final ReaderLoaded state;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAuthor = author.trim().isNotEmpty;

    return Material(
      color: colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: colorScheme.outlineVariant),
            ),
          ),
          child: SizedBox(
            height: kToolbarHeight,
            child: Row(
              children: [
                IconButton(
                  key: const Key('reader_back'),
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Back',
                  onPressed: onBack,
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (hasAuthor)
                        Text(
                          author,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('reader_settings'),
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: 'Reading settings',
                  onPressed: () =>
                      showReadingSettingsSheet(context, cubit, state),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.state, required this.cubit});

  final ReaderLoaded state;
  final ReaderCubit cubit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final settings = state.settings;
    final percent = state.totalPages <= 0
        ? 0
        : ((state.displayPage / state.totalPages) * 100).round().clamp(0, 100);

    return Material(
      color: colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: colorScheme.outlineVariant),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1 — read-only progress.
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: ProgressBar(
                        value: state.totalPages <= 0
                            ? 0
                            : state.displayPage / state.totalPages,
                        semanticLabel: '${state.book.title} progress',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(
                      '$percent%  ·  p.${state.displayPage} / ${state.totalPages}',
                      key: const Key('reader_progress_label'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (state.familyLabelVisible)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Text(
                    settings.fontFamily == ReadingFontFamily.serif
                        ? 'Serif'
                        : 'Sans',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              const Divider(),
              // Row 2 — the six quick actions.
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      key: const Key('reader_action_daynight'),
                      // Icon shows the TARGET state.
                      icon: Icon(
                        settings.isNight
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                      color: settings.isNight ? colorScheme.primary : null,
                      tooltip: settings.isNight ? 'Day' : 'Night',
                      onPressed: cubit.toggleDayNight,
                    ),
                    IconButton(
                      key: const Key('reader_action_font_smaller'),
                      icon: const Icon(Icons.text_decrease),
                      tooltip: 'Smaller text',
                      onPressed: ReadingTokens.isMinStep(settings.fontSizeStep)
                          ? null
                          : cubit.decreaseFontSize,
                    ),
                    IconButton(
                      key: const Key('reader_action_font_larger'),
                      icon: const Icon(Icons.text_increase),
                      tooltip: 'Larger text',
                      onPressed: ReadingTokens.isMaxStep(settings.fontSizeStep)
                          ? null
                          : cubit.increaseFontSize,
                    ),
                    IconButton(
                      key: const Key('reader_action_family'),
                      icon: const Icon(Icons.font_download_outlined),
                      tooltip: 'Serif / Sans',
                      onPressed: cubit.toggleFamily,
                    ),
                    IconButton(
                      key: const Key('reader_action_toc'),
                      icon: const Icon(Icons.list),
                      tooltip: 'Contents',
                      onPressed: () =>
                          showReaderTocSheet(context, cubit, state),
                    ),
                    IconButton(
                      key: const Key('reader_action_orientation'),
                      icon: Icon(
                        settings.orientationLock
                            ? Icons.screen_lock_rotation
                            : Icons.screen_rotation,
                      ),
                      color:
                          settings.orientationLock ? colorScheme.primary : null,
                      tooltip: settings.orientationLock
                          ? 'Unlock orientation'
                          : 'Lock orientation',
                      onPressed: cubit.toggleOrientationLock,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
