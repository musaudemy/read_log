import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/reader_action.dart';
import '../../domain/reader_controls_config.dart';
import '../../domain/reader_settings.dart';
import '../cubit/reader_cubit.dart';
import '../reader_action_labels.dart';

/// The reader settings **right-side slide-over panel** (P4 / AC-P4).
///
/// Replaces the former cramped, scroll-heavy modal bottom sheet
/// (`showReadingSettingsSheet`). It is mounted as the reader `Scaffold`'s
/// `endDrawer` (opened ONLY by the ⚙ config button — `endDrawerEnableOpenDrag
/// Gesture: false`, so a right-edge swipe never conflicts with reading / the
/// tap-zone map). Width is ~85% on phones (capped for tablets) and the SAME
/// control widgets as before are grouped into labelled, scannable **sections**
/// — Display / Orientation / Controls / Navigation / Reset — instead of a flat
/// list. It streams the [ReaderCubit] so every toggle reflects live, and it
/// renders ABOVE the brightness scrim (an endDrawer is a top-level overlay).
///
/// No behavioural change to any setting: the palette / family / size / margin /
/// brightness / orientation / volume-keys / tap-zones / go-to-page / reset /
/// use-as-default controls all drive the same cubit setters they always did.
class ReaderSettingsPanel extends StatelessWidget {
  const ReaderSettingsPanel({
    required this.cubit,
    required this.onCustomizeTapZones,
    super.key,
  });

  /// The cubit every control drives (the panel edits the **per-book** override;
  /// "Use as default for new books" writes the global default).
  final ReaderCubit cubit;

  /// Opens the tap-zone editor (P5). The reader owns the launch (it captures a
  /// snapshot of the reading canvas first and disposes the image on close — see
  /// `reader_page.dart`), so the panel's "Customize tap zones" tile just invokes
  /// this rather than pushing the editor itself.
  final VoidCallback onCustomizeTapZones;

  /// The panel width as a fraction of the screen width on phones (P4: ~85%).
  static const double _widthFraction = 0.85;

  /// An upper bound (dp) so the panel never spans an entire tablet/landscape
  /// width — keeps the reading content peeking on the left as a back affordance.
  static const double _maxWidth = 420;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final panelWidth =
        (width * _widthFraction).clamp(0.0, _maxWidth).toDouble();

    return BlocProvider<ReaderCubit>.value(
      value: cubit,
      child: Drawer(
        key: const Key('reader_settings_panel'),
        width: panelWidth,
        child: BlocBuilder<ReaderCubit, ReaderState>(
          builder: (context, state) {
            if (state is! ReaderLoaded) return const SizedBox.shrink();
            return _PanelBody(
              state: state,
              onCustomizeTapZones: onCustomizeTapZones,
            );
          },
        ),
      ),
    );
  }
}

/// The scrollable, sectioned body of the settings panel. Sections are grouped
/// and labelled (not a flat list); the whole body scrolls so the lower sections
/// stay reachable on a short screen / large text scale without clipping.
class _PanelBody extends StatelessWidget {
  const _PanelBody({required this.state, required this.onCustomizeTapZones});

  final ReaderLoaded state;

  /// Opens the tap-zone editor (P5) — delegated up to the reader so it can
  /// snapshot the canvas first (see [ReaderSettingsPanel.onCustomizeTapZones]).
  final VoidCallback onCustomizeTapZones;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ReaderCubit>();
    final settings = state.settings;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Reading settings',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  key: const Key('reader_settings_close'),
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  onPressed: () => _closePanel(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                // ── Display ──────────────────────────────────────────────
                const _SectionHeader(
                  label: 'Display',
                  fieldKey: Key('reader_settings_section_display'),
                ),
                _Field(
                  label: 'Theme',
                  child: SegmentedButton<ReadingPalette>(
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
                ),
                _Field(
                  label: 'Font',
                  child: SegmentedButton<ReadingFontFamily>(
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
                ),
                _Field(
                  label: 'Size',
                  child: _FontSizeStepper(settings: settings, cubit: cubit),
                ),
                _Field(
                  label: 'Margins',
                  child: SegmentedButton<ReadingMargin>(
                    key: const Key('reader_settings_margin'),
                    segments: const [
                      ButtonSegment(
                        value: ReadingMargin.none,
                        label: Text('None'),
                      ),
                      ButtonSegment(
                        value: ReadingMargin.small,
                        label: Text('Small'),
                      ),
                      ButtonSegment(
                        value: ReadingMargin.medium,
                        label: Text('Medium'),
                      ),
                      ButtonSegment(
                        value: ReadingMargin.large,
                        label: Text('Large'),
                      ),
                    ],
                    selected: {settings.readingMargin},
                    onSelectionChanged: (s) => cubit.setMargin(s.first),
                  ),
                ),
                // reader-display-2: the body font-weight 4-way control. Drives the
                // base weight body prose renders at; `<strong>` stays bolder (the
                // node view derives it from the base — light base never makes bold
                // look non-bold).
                _Field(
                  label: 'Font weight',
                  child: SegmentedButton<ReadingFontWeight>(
                    key: const Key('reader_settings_font_weight'),
                    segments: const [
                      ButtonSegment(
                        value: ReadingFontWeight.light,
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ReadingFontWeight.regular,
                        label: Text('Regular'),
                      ),
                      ButtonSegment(
                        value: ReadingFontWeight.medium,
                        label: Text('Medium'),
                      ),
                      ButtonSegment(
                        value: ReadingFontWeight.semibold,
                        label: Text('Bold'),
                      ),
                    ],
                    selected: {settings.fontWeight},
                    onSelectionChanged: (s) => cubit.setFontWeight(s.first),
                  ),
                ),
                // reader-display-2: the line-spacing (space between lines)
                // control. Drives the body prose line-height (leading). A −/+
                // stepper (NOT a SegmentedButton) — the 5 steps (incl. the new
                // `compact`) would overflow the narrow panel as text segments, so
                // it mirrors the font-size stepper instead.
                _Field(
                  label: 'Line spacing',
                  child: _LineSpacingStepper(settings: settings, cubit: cubit),
                ),
                // Epic A / A4: the in-app brightness dimmer. −/+ step the GLOBAL
                // brightness (clamped in ReaderControlsConfig). Reaching it from
                // the panel means a dark screen is never a lock-out (the scrim
                // sits BELOW the panel, which is a top-level overlay). Brightness
                // is global (not per-book) by design (ADR-A2).
                _Field(
                  label: 'Brightness',
                  child: _BrightnessStepper(
                    controls: state.controls,
                    cubit: cubit,
                  ),
                ),

                // ── Orientation ──────────────────────────────────────────
                const _SectionHeader(
                  label: 'Orientation',
                  fieldKey: Key('reader_settings_section_orientation'),
                ),
                // Task 7 / AC-7A: a 3-way forced-orientation control. Choosing
                // Portrait/Landscape forces that orientation, overriding the OS
                // auto-rotate setting.
                _Field(
                  label: 'Screen orientation',
                  child: SegmentedButton<ReaderOrientation>(
                    key: const Key('reader_settings_orientation'),
                    segments: const [
                      ButtonSegment(
                        value: ReaderOrientation.auto,
                        icon: Icon(Icons.screen_rotation),
                        label: Text('Auto'),
                      ),
                      ButtonSegment(
                        value: ReaderOrientation.portrait,
                        icon: Icon(Icons.stay_current_portrait),
                        label: Text('Portrait'),
                      ),
                      ButtonSegment(
                        value: ReaderOrientation.landscape,
                        icon: Icon(Icons.stay_current_landscape),
                        label: Text('Landscape'),
                      ),
                    ],
                    selected: {settings.orientation},
                    onSelectionChanged: (s) => cubit.setOrientation(s.first),
                  ),
                ),

                // ── Controls ─────────────────────────────────────────────
                const _SectionHeader(
                  label: 'Controls',
                  fieldKey: Key('reader_settings_section_controls'),
                ),
                // Epic A / A1: the "Volume keys" section — a master switch + an
                // assignable action per key, driving the cubit's volume setters
                // (global, not per-book — ADR-A2).
                _VolumeKeysSection(cubit: cubit, controls: state.controls),
                const SizedBox(height: AppSpacing.sm),
                // P5: the tap-zone editor entry. The reader owns the launch — it
                // closes this panel, captures a STATIC SNAPSHOT of the reading
                // canvas, then pushes the editor over that image (so the grid is
                // 1:1 with runtime taps) and disposes the image on close (Eng
                // HIGH-1/2). The tile just delegates up via [onCustomizeTapZones].
                ListTile(
                  key: const Key('reader_settings_tap_zones'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.touch_app_outlined),
                  title: const Text('Customize tap zones'),
                  subtitle: Text(
                    'Choose what a single or double tap does in each area',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onCustomizeTapZones,
                ),

                // ── Navigation ───────────────────────────────────────────
                const _SectionHeader(
                  label: 'Navigation',
                  fieldKey: Key('reader_settings_section_navigation'),
                ),
                // Task 5 / AC-5: jump to a specific page (bounded 1..totalPages).
                // The slider only PICKS the target page number live; the jump
                // fires ONLY on Go (or submitting the numeric field), scrolling
                // the canvas as a JUMP (no confirmed-progress change) and closing
                // the panel.
                _GoToPageRow(
                  cubit: cubit,
                  currentPage: state.currentPage,
                  totalPages: state.totalPages,
                ),

                // ── Reset ────────────────────────────────────────────────
                const _SectionHeader(
                  label: 'Reset',
                  fieldKey: Key('reader_settings_section_reset'),
                ),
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
          ),
        ],
      ),
    );
  }
}

/// Closes the settings panel (P4 / AC-P4). The panel is the reader Scaffold's
/// `endDrawer`, which is **not** a Navigator route — so it is closed via the
/// Scaffold ([ScaffoldState.closeEndDrawer]), not `Navigator.pop`. Falls back to
/// a `Navigator.maybePop` if no Scaffold hosts it (defensive — e.g. a future
/// route-mounted use), so the close affordance always works.
void _closePanel(BuildContext context) {
  final scaffold = Scaffold.maybeOf(context);
  if (scaffold != null) {
    // A no-op if the end drawer is already closed; closes it otherwise.
    scaffold.closeEndDrawer();
    return;
  }
  Navigator.of(context).maybePop();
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

/// A labelled section header inside the panel — a small, tinted, uppercase-ish
/// caption above its group of controls, so the panel reads as scannable groups
/// rather than a flat list (P4 / AC-P4).
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, required this.fieldKey});

  final String label;
  final Key fieldKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.lg,
        bottom: AppSpacing.sm,
      ),
      child: Text(
        label,
        key: fieldKey,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// A single labelled control row inside a section: a small label above its
/// [child] control, with consistent vertical rhythm.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

/// The font-size stepper (lifted verbatim from the old sheet): −/+ icons that
/// step the per-book font size, with a row of filled/outlined dots showing the
/// current step among [ReadingTokens.orderedSteps].
class _FontSizeStepper extends StatelessWidget {
  const _FontSizeStepper({required this.settings, required this.cubit});

  final ReaderSettings settings;
  final ReaderCubit cubit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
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
    );
  }
}

/// The line-spacing stepper (mirrors [_FontSizeStepper]): −/+ icons that step the
/// per-book line spacing one notch tighter/looser, with a row of filled/outlined
/// dots showing the current step among [ReadingTokens.orderedLineSpacings]. A
/// stepper — not a 5-segment `SegmentedButton` — so the five steps (incl. the new
/// `compact`) never overflow the narrow settings panel. Reuses the existing
/// `setLineSpacing` setter (no new cubit API): − applies `lineSpacingDown`, +
/// applies `lineSpacingUp`, a dot tap sets that step directly.
class _LineSpacingStepper extends StatelessWidget {
  const _LineSpacingStepper({required this.settings, required this.cubit});

  final ReaderSettings settings;
  final ReaderCubit cubit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = settings.lineSpacing;
    return Row(
      key: const Key('reader_settings_line_spacing'),
      children: [
        IconButton(
          key: const Key('reader_settings_line_spacing_down'),
          icon: const Icon(Icons.remove),
          tooltip: 'Tighter',
          onPressed: ReadingTokens.isMinLineSpacing(current)
              ? null
              : () =>
                  cubit.setLineSpacing(ReadingTokens.lineSpacingDown(current)),
        ),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final step in ReadingTokens.orderedLineSpacings)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  child: GestureDetector(
                    onTap: () => cubit.setLineSpacing(step),
                    child: Icon(
                      step == current ? Icons.circle : Icons.circle_outlined,
                      size: AppSpacing.md,
                      color: step == current
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          key: const Key('reader_settings_line_spacing_up'),
          icon: const Icon(Icons.add),
          tooltip: 'Looser',
          onPressed: ReadingTokens.isMaxLineSpacing(current)
              ? null
              : () =>
                  cubit.setLineSpacing(ReadingTokens.lineSpacingUp(current)),
        ),
      ],
    );
  }
}

/// The brightness stepper (lifted verbatim from the old sheet): a −/+ pair
/// around a slider, stepping/setting the GLOBAL brightness through the cubit
/// (clamped to `[0.15, 1.0]` in [ReaderControlsConfig]).
class _BrightnessStepper extends StatelessWidget {
  const _BrightnessStepper({required this.controls, required this.cubit});

  final ReaderControlsConfig controls;
  final ReaderCubit cubit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          key: const Key('reader_settings_brightness_down'),
          icon: const Icon(Icons.brightness_low),
          onPressed: controls.brightness <= ReaderControlsConfig.brightnessMin
              ? null
              : cubit.stepBrightnessDown,
        ),
        Expanded(
          child: Slider(
            key: const Key('reader_settings_brightness_slider'),
            min: ReaderControlsConfig.brightnessMin,
            max: ReaderControlsConfig.brightnessMax,
            value: controls.brightness.clamp(
              ReaderControlsConfig.brightnessMin,
              ReaderControlsConfig.brightnessMax,
            ),
            onChanged: (v) => cubit.setBrightness(v),
          ),
        ),
        IconButton(
          key: const Key('reader_settings_brightness_up'),
          icon: const Icon(Icons.brightness_high),
          onPressed: controls.brightness >= ReaderControlsConfig.brightnessMax
              ? null
              : cubit.stepBrightnessUp,
        ),
      ],
    );
  }
}

/// The "Volume keys" section (Epic A / A1 / AC-A1): a master [SwitchListTile]
/// (`volumeKeysEnabled`) plus two action pickers — **Volume up** / **Volume
/// down** — each listing every [ReaderAction] by its display label. The switch
/// and the pickers drive the cubit's volume setters (which write through the
/// global controls store); the action pickers are disabled while the master is
/// off (an off master means the keys do nothing, so a per-key action is moot).
class _VolumeKeysSection extends StatelessWidget {
  const _VolumeKeysSection({required this.cubit, required this.controls});

  final ReaderCubit cubit;
  final ReaderControlsConfig controls;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = controls.volumeKeysEnabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('reader_settings_volume_keys'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Volume key page turns'),
          subtitle: Text(
            'Use the volume buttons to scroll while reading',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          value: enabled,
          onChanged: cubit.setVolumeKeysEnabled,
        ),
        const SizedBox(height: AppSpacing.sm),
        _VolumeActionPicker(
          fieldKey: const Key('reader_settings_volume_up'),
          label: 'Volume up',
          value: controls.volumeUpAction,
          enabled: enabled,
          onChanged: cubit.setVolumeUpAction,
        ),
        const SizedBox(height: AppSpacing.sm),
        _VolumeActionPicker(
          fieldKey: const Key('reader_settings_volume_down'),
          label: 'Volume down',
          value: controls.volumeDownAction,
          enabled: enabled,
          onChanged: cubit.setVolumeDownAction,
        ),
      ],
    );
  }
}

/// A single labelled [ReaderAction] dropdown for the volume section: lists all
/// actions by display label and reports the chosen one. Disabled (greyed) when
/// the volume-keys master is off.
class _VolumeActionPicker extends StatelessWidget {
  const _VolumeActionPicker({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final ReaderAction value;
  final bool enabled;
  final ValueChanged<ReaderAction> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        DropdownButton<ReaderAction>(
          key: fieldKey,
          value: value,
          items: [
            for (final action in ReaderAction.values)
              DropdownMenuItem<ReaderAction>(
                value: action,
                child: Text(action.label),
              ),
          ],
          onChanged: enabled
              ? (action) {
                  if (action != null) onChanged(action);
                }
              : null,
        ),
      ],
    );
  }
}

/// The "Go to page" control (Task 5 / AC-5): a current `p.X / N` label, a live
/// page **slider** (`1..totalPages`), a bounded numeric field accepting
/// `1..totalPages`, and a Go button. A navigation is a JUMP — bookmark-only,
/// never advances confirmed progress — and closes the panel.
///
/// The slider and field are two views of the same target page: **dragging the
/// slider only live-updates the field text** — it does NOT navigate (neither on
/// drag nor on release). Navigation fires **only** when the user presses **Go**
/// (or submits the field): the slider is a convenient way to pick the page
/// number, and Go commits it. This avoids an accidental jump (and the resulting
/// progress-warning prompt) from merely scrubbing the slider. The cubit
/// additionally clamps as a backstop; out-of-range or non-numeric typed input is
/// **rejected** (an inline error shows, no `goToPage` fires).
///
/// Stateful only to own the [TextEditingController] + the transient validation
/// error.
class _GoToPageRow extends StatefulWidget {
  const _GoToPageRow({
    required this.cubit,
    required this.currentPage,
    required this.totalPages,
  });

  final ReaderCubit cubit;

  /// The current 0-based synthetic page (shown 1-based in the label).
  final int currentPage;

  /// Total synthetic pages (the inclusive upper bound for the field + slider).
  final int totalPages;

  @override
  State<_GoToPageRow> createState() => _GoToPageRowState();
}

class _GoToPageRowState extends State<_GoToPageRow> {
  /// A fixed height shared by the page field and the Go button so they align on
  /// a common baseline (no ad-hoc per-widget top padding).
  static const double _controlHeight = 48;

  /// The 1-based lower bound for the page field + slider.
  static const int _minPage = 1;

  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  /// The current 1-based slider position. Seeded to the current page; updated
  /// live as the slider drags (which also rewrites the field text).
  late double _sliderPage;

  @override
  void initState() {
    super.initState();
    _sliderPage = _clampPage(widget.currentPage + 1).toDouble();
  }

  @override
  void didUpdateWidget(covariant _GoToPageRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the slider anchored to the live reading position when it changes
    // (e.g. a jump from elsewhere) and re-clamp if the page count shifts.
    if (oldWidget.currentPage != widget.currentPage ||
        oldWidget.totalPages != widget.totalPages) {
      _sliderPage = _clampPage(widget.currentPage + 1).toDouble();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Clamps a 1-based [page] into `[_minPage, totalPages]`.
  int _clampPage(int page) => page.clamp(_minPage, widget.totalPages).toInt();

  /// Whether the page slider is shown — only when there is more than one page to
  /// move between (a single-page book makes it a no-op, so it is hidden).
  bool get _sliderEnabled => widget.totalPages > 1;

  /// Live slider drag: move the thumb and mirror its value into the field text.
  /// This NEVER navigates — neither on drag nor on release — it only picks the
  /// target page number; pressing **Go** (or submitting the field) performs the
  /// jump. Clears any stale validation error.
  void _onSliderChanged(double value) {
    final page = _clampPage(value.round());
    setState(() {
      _sliderPage = page.toDouble();
      _controller.text = '$page';
      _errorText = null;
    });
  }

  /// Validates the field and, if a valid `1..totalPages` page is entered, jumps
  /// there and closes the panel. Otherwise sets an inline error and does nothing
  /// (no jump).
  void _submit() {
    final raw = _controller.text.trim();
    final n = int.tryParse(raw);
    if (n == null || n < _minPage || n > widget.totalPages) {
      setState(() {
        _errorText = 'Enter a page from $_minPage to ${widget.totalPages}';
      });
      return;
    }
    _jumpTo(n);
  }

  /// Jumps to a valid 1-based [page] (0-based via `goToPage(page - 1)` — a
  /// navigation that never confirms progress) and closes the panel.
  void _jumpTo(int page) {
    widget.cubit.goToPage(page - 1);
    _closePanel(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The label + current position (1-based, like the page badge).
        Row(
          children: [
            Expanded(
              child: Text('Go to page', style: theme.textTheme.labelLarge),
            ),
            Text(
              'p.${widget.currentPage + 1} / ${widget.totalPages}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        // The live page slider: dragging only rewrites the field text — it does
        // NOT navigate (navigation is Go-only). Hidden for a single-page book
        // (no range to move across).
        if (_sliderEnabled)
          Slider(
            key: const Key('reader_goto_slider'),
            min: _minPage.toDouble(),
            max: widget.totalPages.toDouble(),
            value: _sliderPage.clamp(
              _minPage.toDouble(),
              widget.totalPages.toDouble(),
            ),
            label: '${_sliderPage.round()}',
            onChanged: _onSliderChanged,
          ),
        const SizedBox(height: AppSpacing.sm),
        // The numeric field + Go button, vertically centered on a shared height.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                key: const Key('reader_goto_field'),
                controller: _controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.go,
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'Page',
                  hintText: '$_minPage–${widget.totalPages}',
                  errorText: _errorText,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              height: _controlHeight,
              child: FilledButton(
                key: const Key('reader_goto_button'),
                onPressed: _submit,
                child: const Text('Go'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
