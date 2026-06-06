import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../cubit/reader_cubit.dart';
import '../widgets/reader_controls_overlay.dart';
import '../widgets/reader_node_view.dart';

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
/// Manages: immersive system-UI on the canvas (overlay shown ⇒ bars restored),
/// orientation lock, the lazy scroll list of FB2 nodes, scroll→char-offset
/// reporting (feeding the cubit's r7 seam), and the on-exit bookmark flush.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  bool _appliedImmersive = false;
  int _totalChars = 0;
  bool _restoredBookmark = false;

  /// The current loaded nodes (kept so [_onScroll] can read the **top visible
  /// node's** `charOffset` — M-1, content-anchored, device-independent).
  List<Fb2Node> _nodes = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    _enterImmersive();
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

  void _enterImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _exitImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  /// Reports the reading position on scroll as the **top visible node's char
  /// offset** (M-1 / AC-R10/C4). This is *content-anchored*: the same content
  /// position resolves to the same char offset on every device, regardless of
  /// font size / screen / orientation — unlike the old `pixels/maxScrollExtent
  /// * totalChars` pixel ratio, which shifted the saved bookmark when layout
  /// changed. We introspect the list's sliver to find the first laid-out child
  /// whose top is at/below the viewport top and map its `index → charOffset`.
  void _onScroll() {
    if (!_scrollController.hasClients || _totalChars <= 0 || _nodes.isEmpty) {
      return;
    }
    final index = _topVisibleNodeIndex();
    if (index == null) return;
    final offset = _nodes[index].charOffset;
    context.read<ReaderCubit>().onScrollOffset(offset);
  }

  /// The index of the **first node visible at the top of the viewport** — the
  /// laid-out sliver child whose scroll position is the largest one still at or
  /// before the current scroll offset. Returns `null` when the render tree is
  /// not ready (caller no-ops). Pure render-tree introspection; no per-item
  /// keys (keeps the lazy `ListView.builder` cheap — AC-PERF).
  int? _topVisibleNodeIndex() {
    final scrollOffset = _scrollController.position.pixels;
    final sliver = _findSliverList();
    if (sliver == null) return null;

    int? bestIndex;
    double bestLayoutOffset = double.negativeInfinity;
    var child = sliver.firstChild;
    while (child != null) {
      final parentData = child.parentData! as SliverMultiBoxAdaptorParentData;
      final layoutOffset = parentData.layoutOffset;
      final index = parentData.index;
      if (layoutOffset != null && index != null) {
        // The topmost child whose top has scrolled to/above the viewport top.
        if (layoutOffset <= scrollOffset + 0.5 &&
            layoutOffset > bestLayoutOffset) {
          bestLayoutOffset = layoutOffset;
          bestIndex = index;
        }
      }
      child = sliver.childAfter(child);
    }

    // If nothing is at/above the top (e.g. scrolled above the first item),
    // anchor to the first laid-out child so we never report a stale offset.
    if (bestIndex == null) {
      final first = sliver.firstChild;
      if (first != null) {
        final pd = first.parentData! as SliverMultiBoxAdaptorParentData;
        bestIndex = pd.index;
      }
    }
    if (bestIndex == null) return null;
    return bestIndex.clamp(0, _nodes.length - 1);
  }

  /// Locates the [RenderSliverMultiBoxAdaptor] (the `ListView.builder`'s sliver)
  /// under the active scroll position, or `null` if not yet laid out.
  RenderSliverMultiBoxAdaptor? _findSliverList() {
    final scrollableContext = _scrollController.position.context.storageContext;
    final renderObject = scrollableContext.findRenderObject();
    RenderSliverMultiBoxAdaptor? found;
    void visit(RenderObject node) {
      if (found != null) return;
      if (node is RenderSliverMultiBoxAdaptor) {
        found = node;
        return;
      }
      node.visitChildren(visit);
    }

    if (renderObject != null) visit(renderObject);
    return found;
  }

  /// The overlay back button: runs the exit sequence then pops the route.
  ///
  /// The exit sequence is wrapped so a failing on-exit write (e.g. a DB-fault
  /// bookmark flush under disk-full/locked/corrupt) can NEVER block the pop —
  /// the commit/flush is still ATTEMPTED, but the user is never trapped here
  /// (C-2 regression guard). The progress commit itself is already non-throwing.
  Future<void> _onBack() async {
    try {
      await _settleAndCommitOnExit();
    } catch (_) {
      // Exit must still proceed — never trap the user on a write failure.
    }
    if (mounted) context.pop();
  }

  /// Handles a **system/gesture back** on this pushed route (C-2). The
  /// [PopScope] is `canPop: false`, so the framework hands the back here instead
  /// of popping — we run the SAME exit sequence as [_onBack] (settle → optional
  /// Save/Keep dialog → commit), then pop ourselves. Without this, Android
  /// hardware/gesture back would pop the route directly and skip the commit
  /// (AC-R14/R16 defeated on the dominant exit path).
  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop) return; // already popped (canPop was true) — nothing to do.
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
    // AC-R14). Otherwise commit confirmed silently (no nag).
    var save = false;
    if (cubit.exitNeedsDialog && mounted) {
      final choice = await confirmExitProgress(
        context,
        savePage: cubit.bookmarkPage + 1, // 1-based display pages
        keepPage: cubit.confirmedPage + 1,
      );
      save = choice == ExitProgressChoice.save;
    }
    await cubit.commitOnExit(save: save);
  }

  void _applyOrientationLock(bool locked) {
    if (locked) {
      final orientation = MediaQuery.of(context).orientation;
      SystemChrome.setPreferredOrientations(
        orientation == Orientation.portrait
            ? const [DeviceOrientation.portraitUp]
            : const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ],
      );
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _exitImmersive();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ReaderCubit, ReaderState>(
      listenWhen: (prev, next) =>
          prev is ReaderLoaded &&
          next is ReaderLoaded &&
          prev.settings.orientationLock != next.settings.orientationLock,
      listener: (context, state) {
        if (state is ReaderLoaded) {
          _applyOrientationLock(state.settings.orientationLock);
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
        _totalChars = loaded.book.totalChars;
        _nodes = loaded.document.nodes;
        return _LoadedCanvas(
          state: loaded,
          scrollController: _scrollController,
          onBack: _onBack,
          onCanvasTap: () => context.read<ReaderCubit>().toggleOverlay(),
          onImmersive: (overlayVisible) {
            // Restore bars while the overlay shows; go immersive otherwise.
            if (overlayVisible) {
              if (_appliedImmersive) {
                _exitImmersive();
                _appliedImmersive = false;
              }
            } else if (!_appliedImmersive) {
              _enterImmersive();
              _appliedImmersive = true;
            }
          },
          onFirstLayout: () => _maybeRestoreBookmark(loaded),
        );
    }
  }

  /// Restores the resume bookmark on first layout (M-1, the *read* side of the
  /// content-anchored mapping). The saved value is a CHAR OFFSET (device-
  /// independent — C4). We resolve it to the **node** whose `charOffset` is the
  /// largest one at/before the bookmark (the node the user was reading), then
  /// jump by that node's **index ratio** over the content — content-anchored, so
  /// the same saved offset lands on the same node regardless of font/screen
  /// (unlike the prior char→pixel ratio). The next [_onScroll] re-reports the
  /// exact top-visible node's offset, so any residual estimate self-corrects.
  void _maybeRestoreBookmark(ReaderLoaded loaded) {
    if (_restoredBookmark || loaded.book.bookmarkOffset <= 0) {
      _restoredBookmark = true;
      return;
    }
    _restoredBookmark = true;
    final nodes = loaded.document.nodes;
    if (nodes.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      if (max <= 0) return;
      final nodeIndex = _nodeIndexForOffset(nodes, loaded.book.bookmarkOffset);
      // Content-anchored: jump by the target node's position in the node list,
      // not by a char→pixel ratio (which drifts with font size / layout).
      final fraction = nodes.length <= 1
          ? 0.0
          : (nodeIndex / (nodes.length - 1)).clamp(0.0, 1.0);
      _scrollController.jumpTo(fraction * max);
    });
  }

  /// The index of the node whose `charOffset` is the largest one at/before
  /// [offset] (the node containing that reading position). Nodes are in
  /// ascending `charOffset` order, so this is the last node not past [offset].
  int _nodeIndexForOffset(List<Fb2Node> nodes, int offset) {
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
}

/// The loaded reading canvas: a lazy `ListView.builder` over the FB2 nodes on
/// the active reading palette, with the tap-to-reveal overlay on top.
class _LoadedCanvas extends StatelessWidget {
  const _LoadedCanvas({
    required this.state,
    required this.scrollController,
    required this.onBack,
    required this.onCanvasTap,
    required this.onImmersive,
    required this.onFirstLayout,
  });

  final ReaderLoaded state;
  final ScrollController scrollController;
  final VoidCallback onBack;
  final VoidCallback onCanvasTap;
  final ValueChanged<bool> onImmersive;
  final VoidCallback onFirstLayout;

  @override
  Widget build(BuildContext context) {
    final colors = ReadingThemeColors.of(state.settings.palette);
    final nodes = state.document.nodes;

    // Sync the system-bar mode to the overlay visibility after build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onImmersive(state.overlayVisible);
      onFirstLayout();
    });

    final canvas = Container(
      color: colors.readingBackground,
      child: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onCanvasTap,
          child: nodes.isEmpty
              ? _EmptyBookText(colors: colors)
              : Center(
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: kReaderContentMaxWidth),
                    child: ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.xl,
                      ),
                      // Lazy: builds ONLY the on-screen nodes (AC-PERF — the
                      // builder is never asked for every node at once).
                      itemCount: nodes.length,
                      itemBuilder: (context, index) => Fb2NodeView(
                        node: nodes[index],
                        colors: colors,
                        family: state.settings.fontFamily,
                        step: state.settings.fontSizeStep,
                        binaries: state.document.binaries,
                      ),
                    ),
                  ),
                ),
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
        backgroundColor: colors.readingBackground,
        body: Stack(
          children: [
            Positioned.fill(child: canvas),
            if (state.overlayVisible)
              Positioned.fill(
                child: ReaderControlsOverlay(
                  state: state,
                  cubit: context.read<ReaderCubit>(),
                  onBack: onBack,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The capped reading-column width on wide screens (design-spec B.1 — keeps
/// landscape lines from being fatiguingly long). A named token.
const double kReaderContentMaxWidth = 680;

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
