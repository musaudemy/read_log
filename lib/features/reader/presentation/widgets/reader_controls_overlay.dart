import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../cubit/reader_cubit.dart';
import 'reader_bookmarks_sheet.dart';
import 'reader_toc_sheet.dart';

/// The tap-to-reveal controls overlay (Epic A / A5 — the single top bar).
///
/// Epic A collapses the former two control strips into **one** pinned top bar
/// on the app `ColorScheme` (chrome, not the reading canvas). **P3 / AC-P3**
/// drops the pointless single-item ⋮ overflow and promotes **Select text** to a
/// direct bar button:
///
///   `← back · title (ellipsized) · [day/night] [TOC] [select-text] · [⚙ settings]`
///
/// The old `_BottomBar` (day/night, A−, A+, serif/sans, TOC, orientation) is
/// **removed**: font size/family, orientation and margin all live in the
/// settings **panel** (P4 / AC-P4 — the ⚙ button opens the right-side
/// `endDrawer`, NOT the former bottom sheet); **TOC moved onto the bar** (the
/// only path to the contents sheet). The transient serif/sans **family-flash
/// label** (`familyLabelVisible`) is **re-homed** onto the top bar (it no longer
/// lives in the deleted bottom bar). Each action calls a [ReaderCubit] mutator;
/// all are tokens-only and ≥ 48dp tap targets.
class ReaderControlsOverlay extends StatelessWidget {
  const ReaderControlsOverlay({
    required this.state,
    required this.cubit,
    required this.onBack,
    required this.onOpenSettings,
    super.key,
  });

  /// The current loaded reader state (title, progress, settings).
  final ReaderLoaded state;

  /// The cubit the actions drive.
  final ReaderCubit cubit;

  /// Exit action (the route pop, which also flushes the bookmark / r7 commit).
  final VoidCallback onBack;

  /// Opens the right-side reading-settings panel (P4 / AC-P4) — the ⚙ config
  /// button's action, replacing the former `showReadingSettingsSheet` bottom
  /// sheet.
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    // Only the top bar — the reading canvas below stays unobstructed (the
    // former bottom bar is gone; the `Column` keeps the bar pinned to the top).
    return Column(
      children: [
        _TopBar(
          title: state.book.title,
          author: state.book.author,
          cubit: cubit,
          state: state,
          onBack: onBack,
          onOpenSettings: onOpenSettings,
        ),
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
    required this.onOpenSettings,
  });

  final String title;
  final String author;
  final ReaderCubit cubit;
  final ReaderLoaded state;
  final VoidCallback onBack;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final settings = state.settings;
    final hasAuthor = author.trim().isNotEmpty;

    return Material(
      key: const Key('reader_top_bar'),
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
                // The transient serif/sans confirmation label, re-homed off the
                // deleted bottom bar (design-spec B.3 #4). Flashes when
                // `familyLabelVisible` (the cubit's 1500ms timer clears it).
                if (state.familyLabelVisible)
                  Padding(
                    key: const Key('reader_family_flash'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    child: Text(
                      settings.fontFamily == ReadingFontFamily.serif
                          ? 'Serif'
                          : 'Sans',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                // Day/night quick-toggle (icon shows the TARGET state, tinted
                // when night is active).
                IconButton(
                  key: const Key('reader_action_daynight'),
                  icon: Icon(
                    settings.isNight
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                  color: settings.isNight ? colorScheme.primary : null,
                  tooltip: settings.isNight ? 'Day' : 'Night',
                  onPressed: cubit.toggleDayNight,
                ),
                // TOC — non-negotiable on the bar; the only path to the contents
                // sheet (it is NOT in the settings sheet).
                IconButton(
                  key: const Key('reader_action_toc'),
                  icon: const Icon(Icons.list),
                  tooltip: 'Contents',
                  onPressed: () => showReaderTocSheet(context, cubit, state),
                ),
                // P3 / AC-P3: Select text is now a DIRECT bar button (the ⋮
                // overflow held only this one item — pointless). Task 1 / AC-1B:
                // tapping it enters the opt-in text-selection mode (the cubit
                // also hides the overlay), so a drag selects and copy works; back
                // exits the mode.
                IconButton(
                  key: const Key('reader_action_select'),
                  icon: const Icon(Icons.text_fields),
                  tooltip: 'Select text',
                  onPressed: cubit.enterSelectionMode,
                ),
                // Epic C / C-S1b: the bookmarks button opens the dedicated
                // bookmarks sheet (the ONLY path to it — owner's choice). A
                // single bar icon; "Bookmark this page" lives IN the sheet (no
                // second create-bookmark bar icon).
                IconButton(
                  key: const Key('reader_action_bookmarks'),
                  icon: const Icon(Icons.bookmarks_outlined),
                  tooltip: 'Bookmarks',
                  onPressed: () =>
                      showReaderBookmarksSheet(context, cubit, state),
                ),
                // P4 / AC-P4: the ⚙ config button now opens the RIGHT-SIDE
                // settings panel (the reader Scaffold's `endDrawer`) instead of
                // the former modal bottom sheet.
                IconButton(
                  key: const Key('reader_settings'),
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: 'Reading settings',
                  onPressed: onOpenSettings,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
