import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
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

  void _onScroll() {
    if (!_scrollController.hasClients || _totalChars <= 0) return;
    final position = _scrollController.position;
    final max = position.maxScrollExtent;
    final fraction = max <= 0 ? 0.0 : (position.pixels / max).clamp(0.0, 1.0);
    final offset = (fraction * _totalChars).round();
    context.read<ReaderCubit>().onScrollOffset(offset);
  }

  Future<void> _onBack() async {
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

    if (mounted) context.pop();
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
        switch (state) {
          case ReaderLoading():
            return const _LoadingCanvas();
          case ReaderError(:final message):
            return _ErrorCanvas(message: message, onBack: () => context.pop());
          case ReaderLoaded loaded:
            _totalChars = loaded.book.totalChars;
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
      },
    );
  }

  void _maybeRestoreBookmark(ReaderLoaded loaded) {
    if (_restoredBookmark || loaded.book.bookmarkOffset <= 0) {
      _restoredBookmark = true;
      return;
    }
    _restoredBookmark = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      if (max <= 0 || _totalChars <= 0) return;
      final fraction =
          (loaded.book.bookmarkOffset / _totalChars).clamp(0.0, 1.0);
      _scrollController.jumpTo(fraction * max);
    });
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
