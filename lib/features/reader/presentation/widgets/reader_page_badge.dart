import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/reader_page_change.dart';
import '../cubit/reader_cubit.dart';

/// How long the transient page badge stays visible after the last page change
/// before it fades out (Task 4 / AC-4B). A named token, not a magic literal, so
/// the auto-hide test tracks the source.
const Duration kReaderBadgeHoldDuration = Duration(milliseconds: 1600);

/// The fade in/out duration of the badge.
const Duration kReaderBadgeFadeDuration = Duration(milliseconds: 200);

/// A transient **page-number badge** at the top-left of the reading canvas
/// (Task 4 / AC-4B) — it replaces the removed persistent progress row. It shows
/// `p.X / N` and appears on **any** page-boundary crossing (forward AND backward)
/// and on a jump, then auto-hides [kReaderBadgeHoldDuration] after the last
/// change.
///
/// **Driver:** [ReaderCubit.pageChanges] — that stream fires on every visible
/// page change carrying the direction (the offset moves either way) and the
/// `isJump` flag, so it surfaces backward scrolls and TOC/go-to jumps too (a
/// `currentPage`-only listener would miss a same-page jump). It lives in the
/// canvas `Stack` (visible during normal reading, independent of the overlay).
///
/// Tokens-only: the pill uses the app `ColorScheme` chrome surface (it floats
/// over the reading canvas like the overlay bars, not the reading palette) and
/// the M3 type scale; no raw color/size literals.
class ReaderPageBadge extends StatefulWidget {
  const ReaderPageBadge({
    required this.cubit,
    required this.totalPages,
    required this.initialPage,
    super.key,
  });

  /// The cubit whose [ReaderCubit.pageChanges] drives the badge.
  final ReaderCubit cubit;

  /// Total synthetic pages (for the `/ N` suffix).
  final int totalPages;

  /// The 0-based page the reader opened on (the restored position). Seeds the
  /// "last page" so the **initial** position report (the first `itemPositions`
  /// settle reports the open page as a scroll) does NOT flash the badge — only a
  /// genuine page-boundary *crossing* does (AC-4B "crosses a page boundary").
  final int initialPage;

  @override
  State<ReaderPageBadge> createState() => _ReaderPageBadgeState();
}

class _ReaderPageBadgeState extends State<ReaderPageBadge> {
  StreamSubscription<ReaderPageChange>? _sub;
  Timer? _hideTimer;

  /// Whether the badge is currently shown (drives the [AnimatedOpacity]).
  bool _visible = false;

  /// The 0-based page last seen. Seeded from the open page so the initial
  /// position report is not treated as a crossing.
  late int _lastPage = widget.initialPage;

  /// The 1-based page to display (`p.X`).
  late int _displayPage = widget.initialPage + 1;

  @override
  void initState() {
    super.initState();
    // A page change to a NEW page (forward / backward / jump) flashes the badge.
    _sub = widget.cubit.pageChanges.listen(_onPageChange);
  }

  void _onPageChange(ReaderPageChange change) {
    if (!mounted) return;
    // Only a genuine boundary crossing (the page actually changed) flashes — the
    // initial offset-0 settle at open reports the open page, which equals
    // `_lastPage`, so it stays hidden at rest (AC-4B / TC-BADGE-001).
    if (change.page == _lastPage) return;
    setState(() {
      _lastPage = change.page;
      // `change.page` is the 0-based synthetic page; display is 1-based.
      _displayPage = change.page + 1;
      _visible = true;
    });
    _hideTimer?.cancel();
    _hideTimer = Timer(kReaderBadgeHoldDuration, () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    unawaited(_sub?.cancel());
    _sub = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Positioned(
      top: AppSpacing.md,
      left: AppSpacing.md,
      child: SafeArea(
        child: IgnorePointer(
          // The badge never eats the canvas tap-to-reveal (it is presentational).
          child: AnimatedOpacity(
            key: const Key('reader_page_badge'),
            opacity: _visible ? 1 : 0,
            duration: kReaderBadgeFadeDuration,
            child: Material(
              color: colorScheme.inverseSurface,
              elevation: 2,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Text(
                  'p.$_displayPage / ${widget.totalPages}',
                  key: const Key('reader_page_badge_label'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onInverseSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
