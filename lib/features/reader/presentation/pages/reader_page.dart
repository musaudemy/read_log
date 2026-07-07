import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/reader/volume_key_channel.dart';
import '../../../../core/text/reading_hyphenator.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/reader_action.dart';
import '../../domain/reader_controls_config.dart';
import '../../domain/reader_settings.dart';
import '../../domain/reader_tap_geometry.dart';
import '../cubit/reader_cubit.dart';
import '../reader_action_dispatcher.dart';
import '../reader_selection_tracker.dart';
import '../widgets/reader_controls_overlay.dart';
import '../widgets/reader_selection_bar.dart';
import '../widgets/reader_list_item.dart';
import '../widgets/reader_node_view.dart' show HighlightSpan;
import '../widgets/reader_page_badge.dart';
import '../widgets/reader_settings_panel.dart';
import '../widgets/tap_zone_editor.dart';

/// The reader route entry point (design-spec Part B): provides the
/// [ReaderCubit] from the locator (factory-param on `bookId`), opens the book,
/// and hosts the immersive [ReaderScreen]. `/reader/:id`.
class ReaderPage extends StatelessWidget {
  const ReaderPage({required this.bookId, super.key});

  /// The book to open.
  final int bookId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ReaderCubit>(
      create: (_) => getIt<ReaderCubit>()..open(bookId),
      child: const ReaderScreen(),
    );
  }
}

/// The immersive reading canvas + tap-to-reveal overlay (design-spec B.1).
///
/// Manages: **full** immersive system-UI for the entire loaded session (the
/// system status + nav bars stay hidden even while the controls overlay is up —
/// reader-polish-2 Task A / AC-P1; only the overlay's own top/bottom bars are
/// app chrome and render on top), orientation lock, the on-exit bookmark flush,
/// and the back/system-back/background exit-commit orchestration. The
/// **index-based** scroll list (its [ItemScrollController]/[ItemPositionsListener],
/// the position→offset reporting and the `_programmaticJump` suppression guard)
/// lives in [_LoadedCanvas], which owns the [ScrollablePositionedList] lifecycle.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  /// The reader [Scaffold]'s key (P4 / AC-P4): lets the ⚙ config button open the
  /// right-side settings panel ([ReaderSettingsPanel], mounted as the Scaffold's
  /// `endDrawer`) imperatively via [ScaffoldState.openEndDrawer], without relying
  /// on a `Scaffold.of(context)` lookup from inside the overlay.
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Whether immersive has been applied for this session yet (reader-polish-4
  /// Fix A / AC-R1). Immersive is applied EXACTLY ONCE — only after the open
  /// transition completes — and the per-build re-assert ([onImmersive]) is gated
  /// on this so it can never fire mid-push.
  bool _immersiveApplied = false;

  /// The push-route reveal animation we're listening to (until it completes), so
  /// [dispose] can detach the [_onPushAnim] listener if the reader is torn down
  /// before the transition finishes. Null once applied / detached.
  Animation<double>? _pushAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // reader-polish-4 Fix A / AC-R1/R2: do NOT hide the system bars synchronously
    // (that bumped the screen before/during the open slide — owner). Defer to a
    // post-frame callback (the route's reveal animation isn't available
    // synchronously in initState), then apply immersive only ONCE the open
    // transition has completed (or immediately if there is no transition).
    WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleImmersive());
  }

  /// After the first frame, hook the open transition: if the route has no reveal
  /// animation (e.g. a test harness with no push, or it is already completed)
  /// apply immersive now; otherwise apply it once on
  /// [AnimationStatus.completed] (reader-polish-4 Fix A / AC-R1).
  void _scheduleImmersive() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    final anim = route?.animation;
    if (anim == null || anim.status == AnimationStatus.completed) {
      _applyImmersiveOnce();
      return;
    }
    _pushAnim = anim;
    anim.addStatusListener(_onPushAnim);
  }

  /// Open-transition status listener: when the reveal animation completes, hide
  /// the system bars (exactly once) and detach (reader-polish-4 Fix A / AC-R1).
  void _onPushAnim(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _applyImmersiveOnce();
    _pushAnim?.removeStatusListener(_onPushAnim);
    _pushAnim = null;
  }

  /// Hides the system bars for the session — idempotent, fires at most once
  /// (reader-polish-4 Fix A / AC-R1). Until this runs, [_immersiveApplied] is
  /// false and the per-build [onImmersive] re-assert is suppressed (so it can
  /// never re-hide bars during the push transition).
  void _applyImmersiveOnce() {
    if (!mounted || _immersiveApplied) return;
    _enterImmersive();
    _immersiveApplied = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The reader flushes the bookmark when backgrounded (r7 attaches its
    // confirmed-progress commit to the same signal).
    if (state == AppLifecycleState.paused) {
      context
          .read<ReaderCubit>()
          .notifyExit(from: ReaderExitTrigger.background);
    }
  }

  /// Hides the system status + nav bars for the whole reading session (Task A /
  /// AC-P1). `immersiveSticky` keeps them hidden even when the controls overlay
  /// is shown; a swipe can transiently reveal them, so [_LoadedCanvas]
  /// re-asserts this after every overlay toggle / rebuild. Idempotent.
  void _enterImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  /// The per-build re-assert handler wired into [_LoadedCanvas.onImmersive]
  /// (reader-polish-4 Fix A / AC-R1). Re-hiding a sticky-mode swipe-revealed bar
  /// is correct ONCE we are immersive, but it must NEVER fire while the open
  /// transition is still running — that is exactly the mid-slide collapse the
  /// fix removes. So it is gated on [_immersiveApplied]: a no-op until the
  /// transition completes and [_applyImmersiveOnce] has gone immersive; the same
  /// `immersiveSticky` re-assert thereafter.
  void _reassertImmersive() {
    if (_immersiveApplied) _enterImmersive();
  }

  /// Restores the normal edge-to-edge system UI (Task A / AC-P2). Called from
  /// [dispose] so leaving the reader returns the rest of the app to normal — the
  /// immersive mode is scoped strictly to the reader session.
  void _exitImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  /// Opens the right-side reading-settings panel (P4 / AC-P4) — the ⚙ config
  /// button's only action (replacing the former modal bottom sheet). Drives the
  /// Scaffold's `endDrawer` open imperatively via the scaffold key, so the
  /// reading-settings drawer slides in from the right ABOVE the brightness
  /// scrim / canvas.
  void _openSettingsPanel() {
    _scaffoldKey.currentState?.openEndDrawer();
  }

  /// Re-asserts immersive when the settings panel (`endDrawer`) finishes closing
  /// (P4 / AC-P4). Opening/closing a drawer can let the framework restore the
  /// system bars; this keeps the reader immersive on close so the user returns
  /// to a bar-free reading canvas (the open state leaves the bars under the
  /// drawer scrim untouched). Idempotent + gated on [_immersiveApplied].
  void _onEndDrawerChanged(bool isOpen) {
    if (!isOpen) _reassertImmersive();
  }

  /// The overlay back button: runs the exit sequence then pops the route.
  ///
  /// **Task 1 / R-E:** while text-selection mode is active, back **exits the
  /// mode** (returns to normal reading) and does NOT commit/pop. (This path is
  /// only reachable from the overlay, which is hidden in selection mode, so it is
  /// belt-and-braces; the dominant select-mode back is system-back via
  /// [_onPopInvoked].)
  ///
  /// Otherwise the exit sequence is wrapped so a failing on-exit write (e.g. a
  /// DB-fault bookmark flush under disk-full/locked/corrupt) can NEVER block the
  /// pop — the commit/flush is still ATTEMPTED, but the user is never trapped
  /// here (C-2 regression guard). The progress commit itself is already
  /// non-throwing.
  Future<void> _onBack() async {
    if (_exitSelectionModeIfActive()) return;
    try {
      await _settleAndCommitOnExit();
    } catch (_) {
      // Exit must still proceed — never trap the user on a write failure.
    }
    if (mounted) context.pop();
  }

  /// If text-selection mode is active, exit it (Task 1 / AC-1C / R-E) and return
  /// `true` so the caller stops (does NOT settle/commit/pop). The C-2 system-back
  /// commit guard is unaffected: a SECOND back after this — now with
  /// `selectionMode == false` — runs the normal settle→(dialog)→commit→pop.
  bool _exitSelectionModeIfActive() {
    final cubit = context.read<ReaderCubit>();
    final state = cubit.state;
    if (state is ReaderLoaded && state.selectionMode) {
      cubit.exitSelectionMode();
      return true;
    }
    return false;
  }

  /// If the settings `endDrawer` is open, CLOSE it and return `true` so the
  /// caller stops (R-P4 publish-blocker). With `PopScope(canPop: false)` the
  /// route's `popDisposition` short-circuits to `doNotPop` BEFORE the drawer's
  /// own local-history entry can consume the back, so without this guard a back
  /// while the panel is open would wrongly run the exit-commit + pop instead of
  /// just dismissing the drawer. A SECOND back (drawer now closed) falls through
  /// to the normal settle→(dialog)→commit→pop.
  bool _closeEndDrawerIfOpen() {
    final scaffold = _scaffoldKey.currentState;
    if (scaffold != null && scaffold.isEndDrawerOpen) {
      scaffold.closeEndDrawer();
      return true;
    }
    return false;
  }

  /// Handles a **system/gesture back** on this pushed route (C-2). The
  /// [PopScope] is `canPop: false`, so the framework hands the back here instead
  /// of popping — we run the SAME exit sequence as [_onBack] (settle → optional
  /// Save/Keep dialog → commit), then pop ourselves. Without this, Android
  /// hardware/gesture back would pop the route directly and skip the commit
  /// (AC-R14/R16 defeated on the dominant exit path).
  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop) return; // already popped (canPop was true) — nothing to do.
    // R-P4 (publish-blocker): a back while the settings panel (`endDrawer`) is
    // open must CLOSE the panel only — NOT commit/pop. The `PopScope` would
    // otherwise swallow this back into the exit sequence (see
    // [_closeEndDrawerIfOpen]). A second back (panel closed) runs the normal exit.
    if (_closeEndDrawerIfOpen()) return;
    // Task 1 / R-E: while text-selection mode is active, a system/gesture back
    // EXITS the mode (returns to normal reading) and does NOT commit/pop. The
    // C-2 commit-on-system-back guard stays intact — a second back (mode now
    // off) falls through to the normal settle→(dialog)→commit→pop below.
    if (_exitSelectionModeIfActive()) return;
    // The exit sequence is wrapped so a failing on-exit write (e.g. a DB-fault
    // bookmark flush) can NEVER block the pop. Without this guard a throw here
    // — combined with `canPop: false` — would trap the user on the reader
    // (system back does nothing). The commit/flush is still attempted.
    try {
      await _settleAndCommitOnExit();
    } catch (_) {
      // Exit must still proceed — never trap the user on a write failure.
    }
    // Imperatively pop now that the commit finished. A direct Navigator.pop is
    // NOT re-blocked by `canPop: false` (that only governs back *requests*), so
    // this completes the exit the system back asked for. Use the navigator
    // directly (not go_router's `context.pop()`) — we are inside the framework's
    // pop-handling cycle, where a fresh imperative pop is the reliable path.
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  /// The shared exit sequence used by BOTH the overlay back button and the
  /// system-back [PopScope]: settle the final dwell + flush the bookmark, offer
  /// the conditional Save/Keep dialog when skimmed ahead, then commit. The
  /// cubit's `_committed` guard makes a double invocation (back + background
  /// race) a no-op, so this is safe to call once per exit path.
  Future<void> _settleAndCommitOnExit() async {
    final cubit = context.read<ReaderCubit>();

    // Settle the final dwell + flush the bookmark, then decide how to commit.
    await cubit.prepareExit();

    // Skimmed ahead of confirmed progress → offer Save/Keep (default Keep,
    // AC-R14). Otherwise commit confirmed silently (no nag). `exitNeedsDialog`
    // already encodes the R-C bare-open guard (it requires that the bookmark
    // advanced by a real *user scroll this session*, not by restore/jump), so a
    // bare open→back never reaches the dialog (AC-2E).
    var save = false;
    if (cubit.exitNeedsDialog && mounted) {
      final choice = await confirmExitProgress(
        context,
        savePage: cubit.bookmarkPage + 1, // 1-based display pages
        keepPage: cubit.confirmedPage + 1,
      );
      save = choice == ExitProgressChoice.save;
    }

    // reader-polish-5 Fix B (Option B — follow system) / AC-S2: release the
    // reader's forced orientation to the SYSTEM default — an EMPTY list (Android
    // `SCREEN_ORIENTATION_UNSPECIFIED`) — HERE on the real-exit path, while the
    // reader is still the top route, so the OS starts reverting to the phone's
    // system orientation BEFORE the back-transition reveals the home (the old
    // dispose-only reset ran after home was already painted in landscape → the
    // flash). It is placed AFTER the Save/Keep dialog so the dialog never rotates
    // mid-decision, and the subsequent async `commitOnExit` (a DB write) gives
    // the OS a head-start before the pop. `dispose` keeps the same `[]` reset as
    // a fallback for the background→disposed path. NOT a portrait lock (owner
    // chose follow-system, NOT Option A) — `main.dart` is untouched; the
    // in-reader `_applyOrientation` is unchanged. Brief async OS rotation may
    // remain (the accepted Option-B caveat).
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);

    await cubit.commitOnExit(save: save);
  }

  /// Forces the screen orientation for the chosen [orientation] via
  /// `SystemChrome.setPreferredOrientations` (reader-fixes Task 7 / AC-7A/7B):
  ///  * `auto` → all four `DeviceOrientation.values` (follow the device);
  ///  * `portrait` → `[portraitUp, portraitDown]`;
  ///  * `landscape` → `[landscapeLeft, landscapeRight]`.
  ///
  /// Constraining the preferred set to one axis **forces** rotation even when
  /// the OS auto-rotate setting is OFF and the phone is held the other way — the
  /// path the old "lock to current" bool could never reach (the publish bug #7).
  void _applyOrientation(ReaderOrientation orientation) {
    switch (orientation) {
      case ReaderOrientation.auto:
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      case ReaderOrientation.portrait:
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
      case ReaderOrientation.landscape:
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // reader-polish-4 Fix A: detach the open-transition listener if the reader
    // was torn down before the push animation completed (immersive never armed).
    _pushAnim?.removeStatusListener(_onPushAnim);
    _pushAnim = null;
    _exitImmersive();
    // reader-polish-4 Fix B / AC-R3: release the orientation to the SYSTEM
    // default — an EMPTY list (Android `SCREEN_ORIENTATION_UNSPECIFIED`), NOT all
    // four `DeviceOrientation.values` (`FULL_USER`). With OS auto-rotate OFF,
    // `FULL_USER` keeps the reader's forced landscape on exit; an empty list
    // defers to the system, so the app returns to the phone's locked/system
    // orientation (e.g. portrait). The in-reader `_applyOrientation` is unchanged.
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ReaderCubit, ReaderState>(
      // Apply the forced orientation on first load (Loading→Loaded) AND whenever
      // the live `settings.orientation` changes (the overlay cycle / settings
      // sheet) — reader-fixes Task 7 / AC-7A.
      listenWhen: (prev, next) =>
          next is ReaderLoaded &&
          (prev is! ReaderLoaded ||
              prev.settings.orientation != next.settings.orientation),
      listener: (context, state) {
        if (state is ReaderLoaded) {
          _applyOrientation(state.settings.orientation);
        }
      },
      builder: (context, state) {
        // C-2: intercept system/gesture back ONLY while loaded (there is
        // progress to commit). Loading/Error canvases pop freely (nothing to
        // commit), so `canPop` is true for them — their own Back actions work.
        final canPop = state is! ReaderLoaded;
        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: _onPopInvoked,
          child: _buildCanvas(context, state),
        );
      },
    );
  }

  Widget _buildCanvas(BuildContext context, ReaderState state) {
    switch (state) {
      case ReaderLoading():
        return const _LoadingCanvas();
      case ReaderError(:final message):
        return _ErrorCanvas(message: message, onBack: () => context.pop());
      case ReaderLoaded loaded:
        return _LoadedCanvas(
          state: loaded,
          onBack: _onBack,
          // P4 / AC-P4: the reader Scaffold key (drives the settings `endDrawer`)
          // + the ⚙ config button's open action + the on-close immersive
          // re-assert.
          scaffoldKey: _scaffoldKey,
          onOpenSettings: _openSettingsPanel,
          onEndDrawerChanged: _onEndDrawerChanged,
          // Task A / AC-P1 + reader-polish-4 Fix A / AC-R1: re-assert FULL
          // immersive after each rebuild / overlay toggle. The system status +
          // nav bars stay hidden for the whole loaded session — including while
          // the overlay is up (its own bars are app chrome, not system bars).
          // `immersiveSticky` can let a swipe transiently reveal the bars, so
          // re-asserting on every overlay change re-hides them. We NEVER switch
          // to `edgeToEdge` here (the old "restore bars while the overlay shows"
          // branch is gone) — that only happens on [dispose] (AC-P2). Gated via
          // [_reassertImmersive] so it is inert until the open transition has
          // completed (it must not re-hide bars mid-slide — AC-R1). Idempotent.
          onImmersive: _reassertImmersive,
        );
    }
  }
}

/// The loaded reading canvas: an **index-based** [ScrollablePositionedList] over
/// the FB2 nodes on the active reading palette, with the tap-to-reveal overlay
/// on top.
///
/// Stateful because it owns the SPL's [ItemScrollController] +
/// [ItemPositionsListener], the bookmark-restore-once latch, the
/// `_programmaticJump` suppression guard (R-B), and the cubit
/// [ReaderCubit.jumpRequests] subscription (TOC + go-to-page imperative scroll).
class _LoadedCanvas extends StatefulWidget {
  const _LoadedCanvas({
    required this.state,
    required this.onBack,
    required this.scaffoldKey,
    required this.onOpenSettings,
    required this.onEndDrawerChanged,
    required this.onImmersive,
  });

  final ReaderLoaded state;
  final VoidCallback onBack;

  /// The reader Scaffold's key (P4 / AC-P4): owns the settings `endDrawer`, so
  /// [onOpenSettings] can open it imperatively.
  final GlobalKey<ScaffoldState> scaffoldKey;

  /// Opens the right-side settings panel — wired onto the overlay's ⚙ button
  /// (P4 / AC-P4), replacing the former bottom-sheet launch.
  final VoidCallback onOpenSettings;

  /// Notified when the settings `endDrawer` opens/closes (P4 / AC-P4) so the
  /// reader can re-assert immersive on close.
  final ValueChanged<bool> onEndDrawerChanged;

  /// Re-asserts FULL immersive system-UI (Task A / AC-P1). Called after the
  /// first frame and after every overlay toggle so a sticky-mode swipe-reveal of
  /// the system bars is re-hidden. Never restores the bars.
  final VoidCallback onImmersive;

  @override
  State<_LoadedCanvas> createState() => _LoadedCanvasState();
}

class _LoadedCanvasState extends State<_LoadedCanvas> {
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();

  /// The SPL pixel-delta scroll seam (Epic A / A0c): a real
  /// [ScrollOffsetController.animateScroll] over a viewport-fraction pixel delta.
  /// Drives [scrollByViewport] — the ONE scroll primitive the dispatcher's
  /// `scrollUp`/`scrollDown` route to.
  final ScrollOffsetController _scrollOffsetController =
      ScrollOffsetController();

  /// The action dispatcher for this canvas (Epic A / A0c): the single home that
  /// turns a [ReaderAction] into an effect. Constructed in [initState] with
  /// [scrollByViewport] (the view owns the scroll controller). Exposed so the
  /// volume-key handler (A1) and tap dispatch (A2) wire to it next stage.
  late final ReaderActionDispatcher dispatcher;

  /// The latest laid-out viewport height (px), captured in the [LayoutBuilder]
  /// so [scrollByViewport] can convert a viewport *fraction* into a pixel delta.
  /// Falls back to the media-query height before the first layout.
  double _viewportHeightPx = 0;

  /// The latest laid-out **tap box** size (Epic A / A2) — the FULL canvas box
  /// the runtime tap dispatch partitions into the [ReaderControlsConfig]
  /// `tapGridColumns`×`tapGridRows` grid via [cellForLocal]. Captured from the
  /// tap [GestureDetector]'s OWN constraints (a dedicated [LayoutBuilder]
  /// wrapping it), **ignoring the reading margin** — so a painted/tapped screen
  /// location maps 1:1 to the same cell the editor's preview shows (AC-A2b /
  /// TC-A-TAP-006). `Size.zero` until the first layout.
  Size _tapBoxSize = Size.zero;

  /// The [RepaintBoundary] wrapping the reader **canvas** — the same SafeArea box
  /// that defines [_tapBoxSize] (P5 / AC-P5a). Its `toImage` snapshot is captured
  /// when the user opens the tap-zone editor so the editor can render the exact
  /// on-screen reading content under its translucent grid (the image IS the
  /// runtime canvas, so the grid box is automatically 1:1 with runtime taps —
  /// Eng HIGH-1/2). A [GlobalKey] so the boundary's [RenderRepaintBoundary] is
  /// reachable from the (panel-driven) capture without a `context` lookup.
  final GlobalKey _canvasBoundaryKey = GlobalKey();

  /// The cell index a pending **double-tap** landed on (Epic A / A2): captured
  /// in `onDoubleTapDown` (which carries the local position) so the subsequent
  /// `onDoubleTap` (which does not) fires THAT cell's double action. Reset after
  /// each double-tap.
  int? _pendingDoubleCell;

  /// The contiguous-scroll animation duration for a volume/tap viewport scroll
  /// (Epic A / A0c). Short enough to feel responsive, long enough to read as a
  /// smooth glide (not a jump).
  static const Duration _scrollAnimDuration = Duration(milliseconds: 250);

  /// The animation duration for an in-session TOC/go-to jump — a visible
  /// navigation glide to a far node (semantically distinct from a one-viewport
  /// [_scrollAnimDuration] scroll, even where the value currently coincides).
  static const Duration _jumpAnimDuration = Duration(milliseconds: 250);

  StreamSubscription<int>? _jumpSub;

  /// The native volume-key interception seam (P1 / AC-P1). Resolved from the
  /// locator if registered; `null` headlessly (a plain widget test that pumps
  /// `ReaderScreen` without DI), in which case native interception is simply
  /// never armed and the pure-Dart `HardwareKeyboard` handler remains the only
  /// volume path (its on-device HUD-suppression is the part the native seam
  /// adds). Owned by the locator (a lazy singleton), so the canvas never
  /// disposes it — it only flips interception on/off for its own lifetime.
  final VolumeKeyChannel? _volumeKeyChannel =
      getIt.isRegistered<VolumeKeyChannel>() ? getIt<VolumeKeyChannel>() : null;

  /// The native→Dart volume-key subscription (P1). Active only while the master
  /// switch is on AND the seam is present; cancelled in [dispose] and re-armed on
  /// a master-switch change.
  StreamSubscription<ReaderVolumeKey>? _volumeKeySub;

  /// Whether native volume interception is currently armed (P1). When true the
  /// pure-Dart [_handleHardwareKey] must NOT also dispatch — the native path is
  /// authoritative, so this gate prevents a double-dispatch for one press (a real
  /// device delivers both a consumed `dispatchKeyEvent` AND a Flutter key event).
  bool _nativeInterceptionActive = false;

  /// Whether the bookmark has been restored this session (restore runs once on
  /// the first loaded layout). The SPL's `initialScrollIndex` does the actual
  /// landing; we additionally drive [ReaderCubit.jumpToOffset] once so the
  /// **logical** bookmark position is recorded as a `isJump:true` navigation
  /// (never a confirm candidate — AC-2B/2C).
  bool _restoredBookmark = false;

  /// **The core navigation-corruption fix (R-B / AC-2A/2B).** Set true *before*
  /// any programmatic `itemScrollController.jumpTo`/`scrollTo`; while set the
  /// position listener does **not** report the scroll to the cubit (the landing
  /// is already recorded once via [ReaderCubit.jumpToOffset] as a jump). Cleared
  /// only after the scroll operation that set it completes (NOT a fixed timer,
  /// NOT an index threshold — covers the restore-then-immediate-exit race and
  /// backward jumps; see [_onJumpRequest]).
  bool _programmaticJump = false;

  /// True only for the duration of the one-shot first-layout restore. The
  /// restore drives [ReaderCubit.jumpToOffset] to record the logical bookmark as
  /// a jump, which re-emits on [ReaderCubit.jumpRequests]; this flag tells
  /// [_onJumpRequest] to **skip the redundant `scrollTo`** (the list is already
  /// positioned by the SPL's `initialScrollIndex`) so there is exactly ONE
  /// scroll — no double-scroll / cross-fade jank (AC-2C "one jump only").
  bool _restoreInProgress = false;

  /// The last top-node index actually reported to the cubit. The SPL's
  /// `itemPositions` notifier can fire on **every frame** (sub-pixel leading-edge
  /// jitter, post-mount re-layout) even when the reader is idle; reporting only
  /// when the resolved top index *changes* dedupes the flood — it keeps the
  /// tracker/`pageChanges` from emitting an identical position every frame (a
  /// real efficiency fix, and it stops a redundant-emit feedback storm).
  int? _lastReportedIndex;

  /// The aggregating selection tracker (Epic C / C-S2): per-node
  /// `SelectionListener`s register here while in selection mode, so the current
  /// global selection range + reconstructed text drive the selection-mode top
  /// bar's enable/dispatch. Lives for the canvas lifetime (the node views attach
  /// /detach as they scroll in/out); disposed in [dispose].
  final ReaderSelectionTracker _selectionTracker = ReaderSelectionTracker();

  List<Fb2Node> get _nodes => widget.state.document.nodes;

  @override
  void initState() {
    super.initState();
    // Epic A / A0c: the one dispatcher for every input surface. `scrollByViewport`
    // is the view-owned scroll primitive (the scroll controller lives here).
    dispatcher = ReaderActionDispatcher(
      cubit: context.read<ReaderCubit>(),
      scrollByViewport: scrollByViewport,
    );
    // Arm the suppression guard for the restore landing BEFORE any frame, so it
    // does not depend on post-frame-callback ordering vs. the SPL's first
    // `itemPositions` notification (R-B): the very first positions settle at the
    // `initialScrollIndex` (the restored node) must NEVER be reported as a user
    // scroll. The guard clears one frame after the restore's jump request runs
    // (see [_onJumpRequest] / [_clearJumpGuardAfterFrame]); a fresh book
    // (bookmark 0) needs no guard.
    if (widget.state.book.bookmarkOffset > 0 && _nodes.isNotEmpty) {
      _programmaticJump = true;
    }
    // Epic A / A1: a SINGLE high-level hardware-key handler registered on
    // `HardwareKeyboard.instance` (NOT a focus node) so volume keys keep working
    // during text-selection mode and across sheet open/close — the handler is
    // active whenever this canvas is mounted (AC-A1/A1b). Removed in [dispose] so
    // it never leaks across reader sessions.
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    // P1 / AC-P1: arm native volume-key interception iff the master switch is on,
    // and subscribe to the forwarded presses. While native interception is armed
    // the pure-Dart handler stands down (see [_handleHardwareKey]) so there is no
    // double-dispatch. Re-synced on every controls change in [didUpdateWidget].
    _syncNativeVolumeInterception(widget.state.controls.volumeKeysEnabled);
    _itemPositionsListener.itemPositions.addListener(_onPositionsChanged);
    // The view subscribes to the cubit's jump-request stream (TOC tap — AC-2D;
    // go-to-page — Task 5) and performs the actual index-based scroll. The
    // landing is suppressed from confirmed-progress reporting by the guard.
    _jumpSub = context.read<ReaderCubit>().jumpRequests.listen(_onJumpRequest);
  }

  @override
  void didUpdateWidget(covariant _LoadedCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    // P1 / AC-P1: the controls stream re-emits on a master-switch flip → the
    // canvas rebuilds with a fresh `state.controls`. Re-sync native interception
    // so toggling the master switch ON arms it (and OFF disarms it) live, without
    // leaving the reader. Idempotent: a no-change rebuild does nothing.
    final enabled = widget.state.controls.volumeKeysEnabled;
    if (enabled != oldWidget.state.controls.volumeKeysEnabled) {
      _syncNativeVolumeInterception(enabled);
    }
  }

  @override
  void dispose() {
    // Epic A / A1: detach the global volume-key handler so it never leaks across
    // reader sessions (a stale handler dispatching into a disposed cubit).
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    // P1 / AC-P1: disable native interception + drop the forwarded-press
    // subscription so the volume keys work NORMALLY everywhere outside the reader
    // (the channel itself is a locator singleton — we never dispose it here).
    _syncNativeVolumeInterception(false);
    _itemPositionsListener.itemPositions.removeListener(_onPositionsChanged);
    unawaited(_jumpSub?.cancel());
    _jumpSub = null;
    _selectionTracker.dispose();
    super.dispose();
  }

  /// Arms / disarms the **native** volume-key interception (P1 / AC-P1) to match
  /// the master switch [enabled]. When arming: tells the host to consume volume
  /// keys ([VolumeKeyChannel.setInterception]`(true)`) and subscribes to the
  /// forwarded presses, mapping each to the configured up/down action through the
  /// shared [dispatcher]. When disarming: tells the host to stop consuming and
  /// cancels the subscription (so the OS handles volume normally). A no-op when no
  /// channel is registered (headless). Sets [_nativeInterceptionActive] so the
  /// pure-Dart handler stands down while native is authoritative (no double
  /// dispatch).
  void _syncNativeVolumeInterception(bool enabled) {
    final channel = _volumeKeyChannel;
    if (channel == null) return;
    if (enabled) {
      _nativeInterceptionActive = true;
      _volumeKeySub ??= channel.onVolumeKey.listen(_onNativeVolumeKey);
      unawaited(channel.setInterception(true));
    } else {
      _nativeInterceptionActive = false;
      unawaited(_volumeKeySub?.cancel());
      _volumeKeySub = null;
      unawaited(channel.setInterception(false));
    }
  }

  /// Routes a **native** volume-key press (P1 / AC-P1) to the mapped action: it
  /// reads the CURRENT controls ([widget.state] is rebuilt with fresh `controls`
  /// on every cubit emission) and dispatches the up/down action through the shared
  /// [dispatcher] — the same single switch every input surface uses.
  void _onNativeVolumeKey(ReaderVolumeKey key) {
    if (!mounted) return;
    final controls = widget.state.controls;
    dispatcher.dispatch(
      key == ReaderVolumeKey.up
          ? controls.volumeUpAction
          : controls.volumeDownAction,
    );
  }

  /// The global hardware-key handler (Epic A / A1) registered on
  /// `HardwareKeyboard.instance` for the whole mounted lifetime of this canvas.
  /// It reads the **CURRENT** controls ([widget.state] is rebuilt with a fresh
  /// `controls` on every cubit emission, so this is never a stale snapshot) and
  /// delegates the decision to the pure, directly-unit-testable
  /// [handleReaderVolumeKey]: a volume up/down [KeyDownEvent]/[KeyRepeatEvent]
  /// dispatches the mapped action through [dispatcher] and returns `true`
  /// (consume → suppress the volume HUD) when the master is on; otherwise
  /// `false` (the OS changes the volume / handles the key normally). Active even
  /// in selection mode + while sheets are open (not gated on focus — AC-A1b).
  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted) return false;
    // P1 / AC-P1: while NATIVE interception is armed (the on-device authoritative
    // path — it both consumes the volume HUD and forwards the press), the
    // pure-Dart handler must stand down so a single press is not dispatched
    // twice. Headlessly (no channel) native is never armed, so this handler stays
    // the volume path the widget tests exercise.
    if (_nativeInterceptionActive) return false;
    return handleReaderVolumeKey(
      event,
      controls: widget.state.controls,
      dispatcher: dispatcher,
    );
  }

  /// The node index restore should land on (the node containing the persisted
  /// bookmark offset) — resolved via the shared, content-anchored
  /// [nodeIndexForOffset] (NO pixel/`maxScrollExtent` math — AC-2C).
  int get _restoreIndex {
    final offset = widget.state.book.bookmarkOffset;
    if (offset <= 0 || _nodes.isEmpty) return 0;
    return nodeIndexForOffset(_nodes, offset);
  }

  /// Restores the resume bookmark on the first loaded layout. The SPL already
  /// lands at [_restoreIndex] via `initialScrollIndex`; here we additionally
  /// record the **logical** position once through [ReaderCubit.jumpToOffset] so
  /// the bookmark is set as a `isJump:true` navigation (bookmark-only — it can
  /// never advance confirmed progress; AC-2B). Runs at most once.
  void _maybeRestoreBookmark() {
    if (_restoredBookmark) return;
    _restoredBookmark = true;
    final offset = widget.state.book.bookmarkOffset;
    if (offset <= 0 || _nodes.isEmpty) return;
    // The suppression guard was already armed in initState (before any frame);
    // re-affirm it (idempotent) in case a rebuild reset nothing.
    _programmaticJump = true;
    // Record the logical bookmark as a jump. The cubit re-emits it on
    // `jumpRequests` **asynchronously** (broadcast stream), so we arm a
    // consume-once `_restoreInProgress` latch the (later) `_onJumpRequest` reads
    // to skip the redundant scroll — the page is already positioned via
    // `initialScrollIndex`, so this guarantees ONE scroll only (AC-2C). The
    // `_programmaticJump` guard suppresses the resulting position report.
    _restoreInProgress = true;
    context.read<ReaderCubit>().jumpToOffset(offset);
  }

  /// Handles a [ReaderCubit.jumpRequests] event (TOC tap / go-to-page): scrolls
  /// the canvas to the node containing [charOffset] via the **index-based**
  /// [ItemScrollController] (no pixel math), guarding the landing so it is never
  /// reported as a confirmed scroll (R-B).
  ///
  /// The `_programmaticJump` guard is held for the **whole scroll operation**
  /// and cleared deterministically when it finishes — NOT inferred from the
  /// reported index (a *backward* jump's intermediate positions are all > the
  /// target, which an index threshold would mistake for "arrived" and clear too
  /// early, leaking intermediate offsets as user scrolls).
  Future<void> _onJumpRequest(int charOffset) async {
    if (!mounted || _nodes.isEmpty) return;
    final index = nodeIndexForOffset(_nodes, charOffset);
    _programmaticJump = true; // suppress reporting until the scroll settles

    // The landing index is now where the list sits; seed the dedupe latch with
    // it so the SPL's idle re-notifications at the target are suppressed, while
    // a real scroll AWAY (a different index) still reports.
    _lastReportedIndex = index;

    // The first-layout restore already positioned the list via
    // `initialScrollIndex` and re-emitted this offset through `jumpToOffset`;
    // consume the latch and skip the redundant `scrollTo` (no double-scroll).
    // Clear the guard after the next frame settles at the restored index.
    if (_restoreInProgress) {
      _restoreInProgress = false;
      _clearJumpGuardAfterFrame();
      return;
    }

    if (!_itemScrollController.isAttached) {
      _programmaticJump = false;
      return;
    }
    // Animate an in-session TOC/go-to jump (a visible navigation), then release
    // the guard once the animation (and thus all landing position callbacks)
    // has completed.
    try {
      await _itemScrollController.scrollTo(
        index: index,
        alignment: 0,
        duration: _jumpAnimDuration,
      );
    } finally {
      if (mounted) _programmaticJump = false;
    }
  }

  /// Clears the programmatic-jump guard once the current frame has settled —
  /// used for the instant `initialScrollIndex` restore landing (no animation to
  /// await). The next frame's positions are already at the restored node, so by
  /// the time the guard clears the landing has been reported (and suppressed).
  void _clearJumpGuardAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _programmaticJump = false;
    });
  }

  /// Scrolls the canvas by [fraction] of the viewport height — the ONE scroll
  /// primitive the [ReaderActionDispatcher]'s `scrollUp`/`scrollDown` route to
  /// (Epic A / A0c). A negative [fraction] scrolls toward the top, positive
  /// toward the bottom; the magnitude is one viewport fraction (≈ a page).
  ///
  /// **Deliberately a plain CONTIGUOUS scroll** — it does NOT set
  /// [_programmaticJump]. So reading via a volume/tap scroll advances confirmed
  /// progress through the normal dwell pipeline (the position listener fires as
  /// the content glides past → `onScrollOffset` → tracker → confirms on dwell),
  /// exactly like a finger-fling. Only discontinuous TOC/go-to jumps keep the
  /// suppression guard (see [_onJumpRequest]).
  void scrollByViewport(double fraction) {
    if (!mounted) return;
    final viewport = _viewportHeightPx > 0
        ? _viewportHeightPx
        : MediaQuery.sizeOf(context).height;
    _scrollOffsetController.animateScroll(
      offset: fraction * viewport,
      duration: _scrollAnimDuration,
      curve: Curves.easeOut,
    );
  }

  /// Dispatches the **single-tap** action for the cell a tap at [localPosition]
  /// landed on (Epic A / A2): `cellForLocal` over the FULL tap box →
  /// `config.actionForCell(index, isDouble: false)` → `dispatcher.dispatch`.
  ///
  /// **P2 / AC-P2 fallback:** when the resolved single-tap action is
  /// [ReaderAction.none] (an UNCONFIGURED cell), dispatch
  /// [ReaderAction.toggleControls] instead — so out of the box a single tap
  /// ANYWHERE shows/hides the bar (the pre-Epic-A behaviour the owner missed),
  /// while any zone the user explicitly maps still runs its assigned action. The
  /// fallback is SINGLE-tap only; the double-tap path keeps `none` a true no-op
  /// (see [_dispatchPendingDoubleTap]). The caller (the [GestureDetector]) is
  /// wired only while NOT in selection mode, so taps are inert while selecting
  /// text (TC-A-TAP-003).
  void _dispatchSingleTapAt(Offset localPosition) {
    final config = widget.state.controls;
    final index = cellForLocal(
      localPosition.dx,
      localPosition.dy,
      _tapBoxSize,
      config.tapGridColumns,
      config.tapGridRows,
    );
    final action = config.actionForCell(index, isDouble: false);
    dispatcher.dispatch(
      action == ReaderAction.none ? ReaderAction.toggleControls : action,
    );
  }

  /// Records the cell a pending **double-tap** landed on (Epic A / A2): the
  /// double-tap recognizer's `onDoubleTapDown` carries the local position, but
  /// `onDoubleTap` (which actually fires) does not — so the cell is captured
  /// here and consumed in [_dispatchPendingDoubleTap].
  void _recordDoubleTapDown(TapDownDetails details) {
    final config = widget.state.controls;
    _pendingDoubleCell = cellForLocal(
      details.localPosition.dx,
      details.localPosition.dy,
      _tapBoxSize,
      config.tapGridColumns,
      config.tapGridRows,
    );
  }

  /// Dispatches the **double-tap** action for the cell recorded in
  /// [_recordDoubleTapDown] (Epic A / A2). Only armed when the config has at
  /// least one non-`none` double action (so a single-only default tap stays
  /// instant — no 300 ms double-tap timeout — AC-A2b / TC-A-TAP-001).
  void _dispatchPendingDoubleTap() {
    final index = _pendingDoubleCell;
    _pendingDoubleCell = null;
    if (index == null) return;
    final config = widget.state.controls;
    dispatcher.dispatch(config.actionForCell(index, isDouble: true));
  }

  /// Opens the **tap-zone editor** (P5) over a STATIC SNAPSHOT of the current
  /// reading canvas (Eng HIGH-1/2). Wired into the settings panel's "Customize
  /// tap zones" tile.
  ///
  /// Flow: close the settings panel first (so the snapshot captures the reading
  /// content, NOT the panel) → capture the [_canvasBoundaryKey] boundary's image
  /// at the device pixel ratio → push the editor with the `ui.Image`, the exact
  /// [_tapBoxSize] (the box `cellForLocal` partitions — so the editor grid is 1:1
  /// with runtime taps), and the current [ReaderControlsConfig]. The image is
  /// DISPOSED once the editor route pops (no large-image leak — R-P5).
  ///
  /// Capture can fail benignly (the boundary not yet painted, or `toImage`
  /// unsupported on a headless raster) — in that case the editor still opens with
  /// a `null` image (it renders the translucent grid over a plain reading-
  /// background box), so the feature degrades rather than crashing.
  Future<void> _openTapZoneEditor() async {
    if (!mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final controls = widget.state.controls;
    final size = _tapBoxSize;

    // Close the panel (the endDrawer) BEFORE capturing, so the snapshot is the
    // reading content and not the drawer. Let the close settle a frame.
    _closeSettingsPanelForCapture();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    // The snapshot is a NICETY, never a gate: a capture failure must still open
    // the editor (it degrades to a plain reading-background grid). `_captureCanvas
    // Image` already degrades a known failure to `null`; this guard additionally
    // swallows any unforeseen throw so the launch can NEVER be aborted by capture.
    ui.Image? image;
    try {
      image = await _captureCanvasImage();
    } catch (_) {
      image = null;
    }

    if (!mounted) {
      image?.dispose();
      return;
    }
    await navigator.push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => TapZoneEditor(
          cubit: context.read<ReaderCubit>(),
          config: controls,
          snapshot: image,
          snapshotSize: size,
        ),
      ),
    );
    // The editor route has popped — release the snapshot image (it owns no other
    // reference; the editor only renders it).
    image?.dispose();
  }

  /// Closes the settings `endDrawer` via the reader Scaffold so the subsequent
  /// snapshot captures the reading canvas, not the drawer. A no-op if the drawer
  /// is already closed.
  void _closeSettingsPanelForCapture() {
    widget.scaffoldKey.currentState?.closeEndDrawer();
  }

  /// Captures the canvas [RepaintBoundary] as a `ui.Image` at the device pixel
  /// ratio (P5 / AC-P5a). Returns `null` if the boundary is not yet attached or
  /// if rasterising throws — the editor then opens without a backdrop image
  /// rather than crashing (degrade, never block the launch).
  ///
  /// The boundary is already painted by the time this runs: [_openTapZoneEditor]
  /// awaits `endOfFrame` after closing the drawer, so the canvas has laid out and
  /// painted before capture. We therefore do NOT probe `debugNeedsPaint` — that
  /// getter only assigns its result inside an `assert`, so in a release/profile
  /// build (asserts stripped) reading it throws a `LateInitializationError`. That
  /// throw used to escape this method and abort the launch silently (the panel
  /// closed and the editor never pushed — the device-only publish bug). The whole
  /// raster is wrapped so ANY failure degrades to `null`.
  Future<ui.Image?> _captureCanvasImage() async {
    final boundary = _canvasBoundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return null;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    try {
      return await boundary.toImage(pixelRatio: pixelRatio);
    } catch (_) {
      return null;
    }
  }

  /// The position listener: maps the **top-straddling** visible item (R-A rule,
  /// [topVisibleIndex]) → `nodes[index].charOffset` → [ReaderCubit.onScrollOffset]
  /// — but ONLY for a genuine user scroll. While [_programmaticJump] is set
  /// (a restore / TOC / go-to landing) the report is suppressed entirely (the
  /// landing was already recorded once via [ReaderCubit.jumpToOffset] as a jump).
  void _onPositionsChanged() {
    if (!mounted || _programmaticJump) return;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final index = topVisibleIndex(positions, _nodes.length);
    if (index == null) return;
    // Report only on a genuine top-node CHANGE — the SPL re-notifies every
    // frame, so reporting unconditionally would re-emit the same offset to the
    // tracker / pageChanges forever (idle flood). A real scroll moves the index.
    if (index == _lastReportedIndex) return;
    _lastReportedIndex = index;
    context.read<ReaderCubit>().onScrollOffset(_nodes[index].charOffset);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = ReadingThemeColors.of(state.settings.palette);
    final nodes = state.document.nodes;

    // Epic C / C-S3: map the watched domain highlights → the render-only
    // [HighlightSpan] (offsets + colorId) ONCE per build; the per-node
    // [ReaderListItem] slices these to the node it renders. Built every build so
    // a live watch re-emit (a new/removed highlight) repaints reactively
    // (TC-C-RENDER-002). Empty list → the prose views take the allocation-free
    // no-highlight path (a book with no highlights pays zero added cost).
    final highlightSpans = [
      for (final h in state.highlights)
        HighlightSpan(
          startOffset: h.startOffset,
          endOffset: h.endOffset,
          colorId: h.colorId,
        ),
    ];

    // Task A / AC-P1: re-assert FULL immersive after the frame (this build runs
    // on the initial load AND on every overlay toggle, since `overlayVisible`
    // is part of the streamed state), so a sticky-mode swipe-reveal of the
    // system bars is re-hidden. It never restores the bars. Also run the
    // one-shot bookmark restore after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onImmersive();
      _maybeRestoreBookmark();
    });

    // reader-polish-6 / AC-T1/T2: the HORIZONTAL padding is now PROPORTIONAL to
    // the available width — `availableWidth * readingMarginFraction(margin)` —
    // computed inside a [LayoutBuilder] so it tracks portrait↔landscape (a wider
    // screen gets a proportionally wider gutter, so the steps stay distinct and
    // Small stays genuinely small in landscape). This REPLACES the old fixed-px
    // `horizontalPaddingForMargin` gutter + the fixed 680 `kReaderContentMaxWidth`
    // `ConstrainedBox` cap (both removed): the proportional margin is now the
    // SOLE horizontal-width control. `none → fraction 0 → 0 padding → full width`
    // (preserving the owner's edge-to-edge default on every screen). The
    // VERTICAL padding stays `AppSpacing.xl` (unchanged).
    final fraction = readingMarginFraction(state.settings.readingMargin);
    final content = LayoutBuilder(
      builder: (context, constraints) {
        // Use the laid-out width; fall back to the media-query width only if the
        // builder is handed an unbounded width (defensive — the reader canvas is
        // always bounded by the Scaffold body).
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final horizontal = availableWidth * fraction;

        // Epic A / A0c: remember the laid-out viewport height so a volume/tap
        // `scrollByViewport(fraction)` converts the fraction into a pixel delta.
        if (constraints.maxHeight.isFinite && constraints.maxHeight > 0) {
          _viewportHeightPx = constraints.maxHeight;
        }

        // Index-based list: scroll control + position reporting are by node
        // INDEX, not pixel offset — so restore/TOC/go-to are O(1)-ish
        // `jumpTo(index:)`s with no estimated-maxScrollExtent overshoot (the old
        // lazy-list jank + corruption — AC-2C). `itemCount == nodes.length`
        // (R-F): the per-item page break ([ReaderListItem]) is rendered INSIDE
        // the boundary node's item, NOT as its own item, so addressing stays 1:1
        // and `nodes[index]` from the position listener is always valid.
        final list = ScrollablePositionedList.builder(
          itemScrollController: _itemScrollController,
          scrollOffsetController: _scrollOffsetController,
          itemPositionsListener: _itemPositionsListener,
          // Restore lands here on first build (no pixel math, no post-frame
          // double-scroll) — AC-2C.
          initialScrollIndex: _restoreIndex,
          padding: EdgeInsets.symmetric(
            horizontal: horizontal,
            vertical: AppSpacing.xl,
          ),
          // Lazy: builds ONLY the on-screen nodes (AC-PERF — the builder is
          // never asked for every node at once).
          itemCount: nodes.length,
          itemBuilder: (context, index) => ReaderListItem(
            nodes: nodes,
            index: index,
            totalChars: state.book.totalChars,
            colors: colors,
            family: state.settings.fontFamily,
            step: state.settings.fontSizeStep,
            fontWeight: state.settings.fontWeight,
            lineSpacing: state.settings.lineSpacing,
            binaries: state.document.binaries,
            // Epic C / C-S3: the palette is the day/night highlight color
            // source; the highlight spans are sliced per-node inside the item.
            palette: state.settings.palette,
            highlights: highlightSpans,
            // Epic C / C-S2: per-node selection capture is armed ONLY in
            // selection mode — in normal reading the prose nodes are plain
            // `Text.rich` (zero capture overhead). The tracker lives across the
            // mode toggle so a re-flow doesn't lose registrations mid-selection.
            selectionTracker: state.selectionMode ? _selectionTracker : null,
            // The body-hyphenation seam (the "text wrapping" feature) — a
            // render-only dependency resolved from getIt (guarded so a minimal
            // test DI without it degrades to plain ragged-right). NEVER read from
            // ReaderState (it's a stateful cache, not value-comparable).
            hyphenator: getIt.isRegistered<ReadingHyphenator>()
                ? getIt<ReadingHyphenator>()
                : const NoopReadingHyphenator(),
          ),
        );

        // Task 1 / AC-1B: in selection mode the body is wrapped in a
        // SelectionArea so the `Text.rich` nodes become selectable + copyable;
        // in normal mode it is a plain list (the tap is free for the overlay).
        // Epic C / C-S2 / AC-C5 / R-C5: suppress the default FLOATING selection
        // toolbar (`contextMenuBuilder` → an empty box) — the actions live on
        // our selection-mode top bar instead. The drag selection HANDLES survive
        // this (they come from `SelectableRegion`, not the context menu — R-C6,
        // the on-device gate).
        return state.selectionMode
            ? SelectionArea(
                contextMenuBuilder: (_, __) => const SizedBox.shrink(),
                child: list,
              )
            : list;
      },
    );

    // Epic A / A2: arm the double-tap recognizer ONLY when the config maps at
    // least one cell's double-tap to a real action — otherwise the detector uses
    // `onTapUp` alone so the default single-tap fires INSTANTLY (no ~300 ms
    // double-tap timeout — AC-A2b / TC-A-TAP-001). This per-config arming (not
    // per-cell) is the agreed scope: the default map has zero doubles, so the
    // default UX is delay-free.
    final hasAnyDouble =
        state.controls.tapDoubleActions.any((a) => a != ReaderAction.none);
    // Task 1 / AC-1A: in selection mode ALL tap dispatch is suppressed (a drag
    // selects text instead of firing a cell action — TC-A-TAP-003).
    final tapsEnabled = !state.selectionMode;

    final canvas = Container(
      color: colors.readingBackground,
      child: SafeArea(
        // Epic A / A2: a dedicated LayoutBuilder so the tap [GestureDetector]'s
        // OWN box drives the grid — the SAME box the editor preview uses and the
        // full canvas box (reading margin IGNORED), so a screen location maps 1:1
        // between editor and runtime (AC-A2b / TC-A-TAP-006).
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.biggest.isFinite) {
              _tapBoxSize = constraints.biggest;
            }
            // P5 / AC-P5a: the canvas content is wrapped in a RepaintBoundary
            // (keyed by [_canvasBoundaryKey]) so the tap-zone editor can snapshot
            // EXACTLY this box (the same SafeArea/full-canvas box that defines
            // `_tapBoxSize` and that `cellForLocal` partitions). The boundary
            // fills the LayoutBuilder box, so the captured image's logical size
            // is `_tapBoxSize` — the editor renders it 1:1 with runtime cells. It
            // is a child of the GestureDetector so the runtime taps still hit the
            // detector (the boundary only affects compositing, not hit-testing).
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              // Single tap → the cell's single action (instant via onTapUp).
              onTapUp: tapsEnabled
                  ? (d) => _dispatchSingleTapAt(d.localPosition)
                  : null,
              // Double tap → the cell's double action — armed only when some cell
              // has a non-none double (else single taps would incur the timeout).
              onDoubleTapDown:
                  tapsEnabled && hasAnyDouble ? _recordDoubleTapDown : null,
              onDoubleTap: tapsEnabled && hasAnyDouble
                  ? _dispatchPendingDoubleTap
                  : null,
              child: RepaintBoundary(
                key: _canvasBoundaryKey,
                child: nodes.isEmpty ? _EmptyBookText(colors: colors) : content,
              ),
            );
          },
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: colors.isDark
          ? SystemUiOverlayStyle.light
              .copyWith(systemNavigationBarColor: colors.readingBackground)
          : SystemUiOverlayStyle.dark
              .copyWith(systemNavigationBarColor: colors.readingBackground),
      child: Scaffold(
        key: widget.scaffoldKey,
        backgroundColor: colors.readingBackground,
        // P4 / AC-P4: the reading-settings RIGHT-SIDE panel (replaces the former
        // modal bottom sheet). It is an `endDrawer` — a top-level overlay, so it
        // renders ABOVE the brightness scrim + the canvas — opened ONLY by the ⚙
        // config button (`endDrawerEnableOpenDragGesture: false` so a right-edge
        // swipe never conflicts with reading / the tap-zone map). On close we
        // re-assert immersive so the user returns to a bar-free reading canvas.
        endDrawer: ReaderSettingsPanel(
          cubit: context.read<ReaderCubit>(),
          // P5: the reader owns the editor launch — it snapshots the canvas
          // first, pushes the editor over that image, and disposes it on close.
          onCustomizeTapZones: _openTapZoneEditor,
        ),
        endDrawerEnableOpenDragGesture: false,
        onEndDrawerChanged: widget.onEndDrawerChanged,
        body: Stack(
          children: [
            Positioned.fill(child: canvas),
            // Epic A / A4: the brightness dimmer scrim — painted ABOVE the canvas
            // but BELOW the page badge + the controls overlay (z-order: canvas →
            // SCRIM → badge → selecting-bar → overlay), so the badge/overlay stay
            // readable above the dim and the user can always un-dim. `IgnorePointer`
            // so it NEVER intercepts a tap (a touch passes through to the canvas /
            // controls). Opacity = `1.0 - brightness` (1.0 → transparent, floored
            // at 0.15 → 0.85 dim — never fully black; AC-A4).
            Positioned.fill(
              child: _BrightnessScrim(brightness: state.controls.brightness),
            ),
            // Task 4 / AC-4B: the transient top-left page badge — lives in the
            // canvas Stack (visible during normal reading, independent of the
            // overlay), driven by `cubit.pageChanges` (fires forward/back/jump).
            ReaderPageBadge(
              cubit: context.read<ReaderCubit>(),
              totalPages: state.totalPages,
              initialPage: state.currentPage,
            ),
            // Epic C / C-S2 / AC-C5: the selection-mode TOP BAR (replaces the
            // old slim `_SelectingTextBar`) — back/copy/highlight/add-bookmark +
            // a 4-swatch row. It reads the per-node-capture [_selectionTracker]
            // so its actions are enabled only on a non-empty selection and act
            // on the current captured global range / model text.
            if (state.selectionMode)
              ReaderSelectionBar(
                cubit: context.read<ReaderCubit>(),
                tracker: _selectionTracker,
                palette: state.settings.palette,
              ),
            if (state.overlayVisible)
              Positioned.fill(
                child: ReaderControlsOverlay(
                  state: state,
                  cubit: context.read<ReaderCubit>(),
                  onBack: widget.onBack,
                  // P4 / AC-P4: the ⚙ config button opens the right-side panel
                  // (the Scaffold's endDrawer) instead of the bottom sheet.
                  onOpenSettings: widget.onOpenSettings,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The top-visible item index among [positions] (R-A — the position-reporting
/// rule for [ItemPositionsListener]). **Pure** so it is unit-testable
/// (TC-NAV-RESTORE-003) without driving a real list.
///
/// The [ItemPosition] set is **unordered**, so `positions.first` is meaningless.
/// We report the item **straddling the viewport top**:
///  * among items with `itemLeadingEdge <= 0` (their top is at/above the
///    viewport top), pick the one with the **greatest** leading edge (closest to
///    the top — the item the user is actually reading at the top);
///  * if none is at/above the top (e.g. a fresh list scrolled so item 0's top is
///    below the viewport top), pick the item with the **smallest**
///    `itemLeadingEdge >= 0` (the first one below the top).
///
/// The result is clamped to `[0, nodeCount - 1]`. Returns `null` only when
/// [positions] is empty or [nodeCount] is non-positive (caller no-ops).
int? topVisibleIndex(Iterable<ItemPosition> positions, int nodeCount) {
  if (nodeCount <= 0) return null;

  ItemPosition? bestAtOrAbove; // greatest itemLeadingEdge among <= 0
  ItemPosition? bestBelow; // smallest itemLeadingEdge among >= 0
  for (final p in positions) {
    if (p.itemLeadingEdge <= 0) {
      if (bestAtOrAbove == null ||
          p.itemLeadingEdge > bestAtOrAbove.itemLeadingEdge) {
        bestAtOrAbove = p;
      }
    } else {
      if (bestBelow == null || p.itemLeadingEdge < bestBelow.itemLeadingEdge) {
        bestBelow = p;
      }
    }
  }

  final chosen = bestAtOrAbove ?? bestBelow;
  if (chosen == null) return null;
  return chosen.index.clamp(0, nodeCount - 1);
}

/// The index of the node whose `charOffset` is the largest one at/before
/// [offset] (the node containing that reading position). Nodes are in ascending
/// `charOffset` order, so this is the last node not past [offset].
///
/// **Pure + content-anchored** (no pixel/layout input): the same saved offset
/// resolves to the same node index regardless of font size / screen /
/// orientation — the content anchor the restore relies on (AC-2C). Shared by the
/// first-layout restore and the [ReaderCubit.jumpRequests] handler.
int nodeIndexForOffset(List<Fb2Node> nodes, int offset) {
  var result = 0;
  for (var i = 0; i < nodes.length; i++) {
    if (nodes[i].charOffset <= offset) {
      result = i;
    } else {
      break;
    }
  }
  return result;
}

/// Maps a [ReadingMargin] to the reader body's **per-side horizontal margin as
/// a fraction of the available width** (reader-polish-6 / AC-T1). **Pure** (no
/// Flutter import, no width input) so it is unit-testable; the reader multiplies
/// it by the laid-out width to get the actual padding, which is why it now scales
/// with the screen (portrait *and* landscape) instead of being a fixed
/// pixel token:
///  * [ReadingMargin.none] → **0.0** — no gutter ⇒ full-width text (the owner's
///    edge-to-edge default; `0 * width == 0` on every screen);
///  * [ReadingMargin.small] → **0.02** (≈ 2% per side — genuinely small);
///  * [ReadingMargin.medium] → **0.05** (≈ 5% per side);
///  * [ReadingMargin.large] → **0.09** (≈ 9% per side).
///
/// The fractions roughly **double** between steps so the four options read as
/// clearly distinct on any width. They were **halved** 2026-06-16 (was
/// 0.04/0.10/0.18) so even the Large gutter sits tighter than before — the prior
/// steps left too much side margin. This deliberately **replaces** the old
/// fixed-px gutter + the fixed 680 `kReaderContentMaxWidth` cap (both removed in
/// reader-polish-6): the fixed cap snapped the column to 680 + centred it in
/// landscape, producing a big base gutter against which the small px steps were
/// invisible. A proportional margin is the single, screen-aware horizontal-width
/// control.
double readingMarginFraction(ReadingMargin margin) {
  switch (margin) {
    case ReadingMargin.none:
      return 0.0;
    case ReadingMargin.small:
      return 0.02;
    case ReadingMargin.medium:
      return 0.05;
    case ReadingMargin.large:
      return 0.09;
  }
}

/// The **pure** volume-key decision (Epic A / A1) — extracted from the widget so
/// it is directly unit-testable (a [KeyEvent] in, a `bool` out; no `BuildContext`,
/// no focus, no widget pump). [_LoadedCanvasState._handleHardwareKey] delegates
/// here, passing the **current** controls + the canvas dispatcher.
///
/// Contract (AC-A1):
///  * A [KeyDownEvent] / [KeyRepeatEvent] for [LogicalKeyboardKey.audioVolumeUp]
///    or [LogicalKeyboardKey.audioVolumeDown] **and** `controls.volumeKeysEnabled`
///    → dispatch the mapped action ([ReaderControlsConfig.volumeUpAction] /
///    `volumeDownAction`) through [dispatcher] and return `true` (consume the
///    event → suppress the system volume HUD).
///  * Volume key but `volumeKeysEnabled == false` → return `false` (let the OS
///    change the volume normally — the master-off behaviour).
///  * Any other key, or a non-down event (key up) → return `false`.
///
/// It deliberately does **not** gate on selection mode or sheet focus — the
/// handler is registered globally on `HardwareKeyboard.instance` so the keys keep
/// working during selection + across sheet open/close (AC-A1b).
bool handleReaderVolumeKey(
  KeyEvent event, {
  required ReaderControlsConfig controls,
  required ReaderActionDispatcher dispatcher,
}) {
  // Only a press / auto-repeat acts (a key-up must not double-fire / suppress).
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;

  final key = event.logicalKey;
  final isUp = key == LogicalKeyboardKey.audioVolumeUp;
  final isDown = key == LogicalKeyboardKey.audioVolumeDown;
  if (!isUp && !isDown) return false; // not a volume key — system handles it.

  // Master off → let the OS change the volume (no consume, no action).
  if (!controls.volumeKeysEnabled) return false;

  dispatcher
      .dispatch(isUp ? controls.volumeUpAction : controls.volumeDownAction);
  return true; // consumed → suppresses the system volume HUD.
}

/// The in-app brightness dimmer (Epic A / A4): a semi-transparent **black**
/// scrim whose opacity is `1.0 - brightness` (so brightness `1.0` → fully
/// transparent / no dim, the `0.15` floor → `0.85` dim — never fully black, so
/// the badge/overlay above it stay legible). Wrapped in [IgnorePointer] so it
/// can NEVER intercept a touch (taps pass through to the canvas / controls); it
/// is placed BELOW the badge + overlay in the reader Stack so those render on
/// top and the user can always un-dim (AC-A4 / R-A3).
class _BrightnessScrim extends StatelessWidget {
  const _BrightnessScrim({required this.brightness});

  /// The current global brightness (already clamped to `[0.15, 1.0]` by
  /// `ReaderControlsConfig`). The scrim's opacity is `1.0 - brightness`.
  final double brightness;

  @override
  Widget build(BuildContext context) {
    final opacity = (1.0 - brightness).clamp(0.0, 1.0);
    return IgnorePointer(
      child: ColoredBox(
        key: const Key('reader_brightness_scrim'),
        color: Colors.black.withValues(alpha: opacity),
      ),
    );
  }
}

class _EmptyBookText extends StatelessWidget {
  const _EmptyBookText({required this.colors});

  final ReadingThemeColors colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          'This book has no readable content.',
          textAlign: TextAlign.center,
          style: ReadingTextStyles.resolve(
            family: ReadingFontFamily.serif,
            step: ReadingTokens.defaultStep,
            role: ReadingTextRole.body,
          ).copyWith(color: colors.readingTextSecondary),
        ),
      ),
    );
  }
}

/// The loading canvas (parse runs off the UI thread meanwhile).
class _LoadingCanvas extends StatelessWidget {
  const _LoadingCanvas();

  @override
  Widget build(BuildContext context) {
    final colors = ReadingThemeColors.of(ReadingPalette.paper);
    return Scaffold(
      backgroundColor: colors.readingBackground,
      body: const Center(child: CircularProgressIndicator()),
    );
  }
}

/// The full-bleed error canvas (missing file / parse failed) on the reading
/// background, with a single "Back to library" action (design-spec E.2). No
/// crash, no raw error string.
class _ErrorCanvas extends StatelessWidget {
  const _ErrorCanvas({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = ReadingThemeColors.of(ReadingPalette.paper);
    return Scaffold(
      backgroundColor: colors.readingBackground,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 56,
                color: colors.readingTextSecondary,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                message,
                key: const Key('reader_error_message'),
                textAlign: TextAlign.center,
                style: ReadingTextStyles.resolve(
                  family: ReadingFontFamily.serif,
                  step: ReadingTokens.defaultStep,
                  role: ReadingTextRole.body,
                ).copyWith(color: colors.readingText),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: onBack,
                child: const Text('Back to library'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
