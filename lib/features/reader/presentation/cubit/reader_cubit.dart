import 'dart:async';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/fb2/fb2_parser.dart';
import '../../../../core/fb2/synthetic_pages.dart';
import '../../../../core/reader/reading_tracker.dart';
import '../../../../core/theme/reading_theme.dart';
import '../../../../core/utils/failures.dart';
import '../../../../core/utils/result.dart';
import '../../../books/domain/book_repository.dart';
import '../../data/fb2_parse_runner.dart';
import '../../domain/reader_book.dart';
import '../../domain/reader_page_change.dart';
import '../../domain/reader_repository.dart';
import '../../domain/reader_settings.dart';
import '../../domain/reader_settings_store.dart';

part 'reader_state.dart';

/// Drives the continuous-scroll FB2 reader (sp-r6).
///
/// Owns: load (FB2 parsed **off the UI thread** with a timeout → error state,
/// Eng C7), live + persisted reading settings (global default vs per-book
/// override), the tap-to-reveal overlay, TOC navigation, scroll→synthetic-page
/// mapping, and the resume **bookmark** (restore on open + throttled persist).
///
/// Depends only on the [ReaderRepository] / [ReaderSettingsStore]
/// **interfaces** (AC-R19) and the pure parse seam — no Drift/transport types.
///
/// **r7 progress tracking.** Each visible-page change ([onScrollOffset] /
/// [jumpToOffset]) feeds the pure [ReadingTracker] (with the injected clock as
/// the dwell timestamp) and emits a [ReaderPageChange] on [pageChanges]. The
/// tracker maintains monotonic **confirmed** progress (dwell-floor + contiguous
/// scroll only — AC-R11/R12) decoupled from the latest-position **bookmark**
/// (AC-R13). On [notifyExit] the cubit settles the tracker and commits — ONCE —
/// the confirmed page through [BookRepository.updateCurrentPage] (the unchanged
/// engine; AC-NF5), applying the C3 tail rule, and persists `confirmedOffset`.
/// When the reader skimmed *ahead* of confirmed, the UI offers a Save/Keep
/// choice ([exitNeedsDialog]); the cubit exposes [commitOnExit] for both
/// branches (AC-R14).
class ReaderCubit extends Cubit<ReaderState> {
  ReaderCubit({
    required ReaderRepository repository,
    required ReaderSettingsStore settingsStore,
    required BookRepository bookRepository,
    Fb2ParseRunner parseRunner = isolateParseFb2,
    DateTime Function() clock = DateTime.now,
    Duration parseTimeout = const Duration(seconds: 20),
    Duration bookmarkThrottle = const Duration(seconds: 3),
    Duration dwellFloor = kReadingDwellFloor,
  })  : _repository = repository,
        _settingsStore = settingsStore,
        _bookRepository = bookRepository,
        _parseRunner = parseRunner,
        _clock = clock,
        _parseTimeout = parseTimeout,
        _bookmarkThrottle = bookmarkThrottle,
        _dwellFloor = dwellFloor,
        super(const ReaderLoading());

  final ReaderRepository _repository;
  final ReaderSettingsStore _settingsStore;

  /// The books write-path interface (AC-R19): the exit-commit calls its
  /// **unchanged** [BookRepository.updateCurrentPage] (the single clamp source).
  final BookRepository _bookRepository;
  final Fb2ParseRunner _parseRunner;

  /// The injected "now" seam — drives the bookmark-persist throttle so tests
  /// advance a fake clock deterministically (no wall-clock waits).
  final DateTime Function() _clock;

  final Duration _parseTimeout;
  final Duration _bookmarkThrottle;
  final Duration _dwellFloor;

  /// Visible-page-change notifications (scroll + jumps). Broadcast so widgets /
  /// tests can observe them without consuming the cubit's own use.
  final StreamController<ReaderPageChange> _pageChanges =
      StreamController<ReaderPageChange>.broadcast();

  /// The stream of [ReaderPageChange]s (AC-R13). Subscribe here.
  Stream<ReaderPageChange> get pageChanges => _pageChanges.stream;

  StreamSubscription<ReaderSettings>? _settingsSub;

  /// The pure dwell/monotonic-progress tracker — created on [open] seeded from
  /// the book's persisted confirmed/bookmark offsets. `null` until loaded.
  ReadingTracker? _tracker;

  /// Whether the exit-commit has already run for this session — so a back +
  /// background race commits **exactly once** (TC-R7-EXIT-005).
  bool _committed = false;

  int? _bookId;

  /// The last char offset we actually persisted, and when — the throttle state.
  int? _lastPersistedOffset;
  DateTime? _lastPersistAt;
  Timer? _familyLabelTimer;

  /// The current furthest-visible char offset (r7 seam surface). `0` until
  /// loaded.
  int get currentCharOffset =>
      state is ReaderLoaded ? (state as ReaderLoaded).currentCharOffset : 0;

  /// The current 0-based synthetic page (r7 seam surface). `0` until loaded.
  int get currentPage =>
      state is ReaderLoaded ? (state as ReaderLoaded).currentPage : 0;

  // ---- Load -----------------------------------------------------------------

  /// Opens [bookId]: loads the book, reads + parses the FB2 off the UI thread
  /// (timeout → error), resolves the effective settings, restores the bookmark,
  /// and subscribes for live setting changes. Maps any failure to a typed error
  /// state (never a hang/crash, never raw XML).
  Future<void> open(int bookId) async {
    _bookId = bookId;
    emit(const ReaderLoading());

    final ReaderBook? book;
    try {
      book = await _repository.getReaderBook(bookId);
    } catch (_) {
      _emitParseFailed();
      return;
    }
    if (book == null) {
      _emitParseFailed();
      return;
    }

    final Uint8List bytes;
    try {
      bytes = await _repository.readBookBytes(book);
    } on BookFileMissingFailure catch (e) {
      emit(ReaderError(kind: ReaderErrorKind.missingFile, message: e.message));
      return;
    } catch (_) {
      _emitParseFailed();
      return;
    }

    // H-2: reject an over-cap file BEFORE parsing (AC-PARSE-ROBUST) — a
    // pathologically large file can never run the (CPU/memory-bound) parse.
    if (bytes.length > kMaxFb2Bytes) {
      emit(
        const ReaderError(
          kind: ReaderErrorKind.parseFailed,
          message: 'This book is too large to open.',
        ),
      );
      return;
    }

    final Fb2Document document;
    try {
      document = await _parseRunner(bytes, timeout: _parseTimeout);
    } on Fb2ParseException catch (e) {
      emit(ReaderError(kind: ReaderErrorKind.parseFailed, message: e.message));
      return;
    } on TimeoutException {
      // Off-thread parse exceeded the budget — surface a friendly error so the
      // UI can offer retry rather than hang (Eng C7 / AC-PERF).
      emit(
        const ReaderError(
          kind: ReaderErrorKind.parseFailed,
          message: 'This book is taking too long to open. Please try again.',
        ),
      );
      return;
    } catch (_) {
      _emitParseFailed();
      return;
    }

    final settings = await _settingsStore.effectiveFor(bookId);

    final totalPages = SyntheticPages.totalPages(book.totalChars);
    final restoreOffset = book.bookmarkOffset;
    _lastPersistedOffset = restoreOffset;
    _lastPersistAt = _clock();

    // Seed the pure tracker from the persisted positions so re-reading earlier
    // pages can never lower confirmed progress (monotonic up-only — AC-R11).
    _committed = false;
    _tracker = ReadingTracker(
      initialConfirmedOffset: book.confirmedOffset,
      initialBookmarkOffset: book.bookmarkOffset,
      dwellFloor: _dwellFloor,
    );

    emit(
      ReaderLoaded(
        book: book,
        document: document,
        settings: settings,
        currentCharOffset: restoreOffset,
        currentPage: SyntheticPages.pageForOffset(
          restoreOffset,
          totalChars: book.totalChars,
        ),
        totalPages: totalPages,
        overlayVisible: false,
        familyLabelVisible: false,
      ),
    );

    // Live settings: re-emit when the global or per-book row changes (AC-R8).
    await _settingsSub?.cancel();
    _settingsSub = _settingsStore.watchEffectiveFor(bookId).listen((s) {
      final current = state;
      if (current is ReaderLoaded) {
        emit(current.copyWith(settings: s));
      }
    });
  }

  void _emitParseFailed() => emit(
        const ReaderError(
          kind: ReaderErrorKind.parseFailed,
          message: "This book couldn't be opened. Is it a valid .fb2?",
        ),
      );

  // ---- Scroll → page + bookmark --------------------------------------------

  /// Reports the current furthest-visible [charOffset] from a **normal scroll**
  /// (not a jump). Updates the synthetic page, throttles the bookmark persist,
  /// and emits a non-jump [ReaderPageChange] for r7 (AC-R7/R10/R13).
  void onScrollOffset(int charOffset) =>
      _updatePosition(charOffset, isJump: false);

  /// Jumps the reading position to [charOffset] (a TOC/go-to **navigation**):
  /// updates the page, persists the bookmark, and emits a **jump**
  /// [ReaderPageChange] so r7 moves the bookmark only — never confirmed
  /// progress (AC-R13).
  void jumpToOffset(int charOffset) =>
      _updatePosition(charOffset, isJump: true, forceBookmark: true);

  /// Convenience for the TOC sheet: jump to a [TocEntry]'s char offset.
  void jumpToToc(TocEntry entry) => jumpToOffset(entry.charOffset);

  void _updatePosition(
    int charOffset, {
    required bool isJump,
    bool forceBookmark = false,
  }) {
    final current = state;
    if (current is! ReaderLoaded) return;

    final clamped = charOffset < 0 ? 0 : charOffset;
    final page = SyntheticPages.pageForOffset(
      clamped,
      totalChars: current.book.totalChars,
    );

    if (clamped != current.currentCharOffset || page != current.currentPage) {
      emit(current.copyWith(currentCharOffset: clamped, currentPage: page));
    }

    // Feed the pure tracker: a normal scroll is a confirm candidate; a jump
    // moves the bookmark only (AC-R13). Dwell is measured from the injected
    // clock — the time until the NEXT change settles the previous page.
    _tracker?.onPageChange(clamped, isJump: isJump, at: _clock());

    // Notify on every visible-page change (carry the jump flag).
    _pageChanges.add(
      ReaderPageChange(charOffset: clamped, page: page, isJump: isJump),
    );

    _maybePersistBookmark(clamped, force: forceBookmark);
  }

  /// Persists the bookmark on a throttled (~few-second) cadence (C4): writes if
  /// [force]d (a jump), or if at least [_bookmarkThrottle] has elapsed since the
  /// last persist and the offset actually moved. Uses the injected clock.
  void _maybePersistBookmark(int charOffset, {bool force = false}) {
    final bookId = _bookId;
    if (bookId == null) return;
    if (!force && charOffset == _lastPersistedOffset) return;

    final now = _clock();
    final due = _lastPersistAt == null ||
        now.difference(_lastPersistAt!) >= _bookmarkThrottle;
    if (!force && !due) return;

    _lastPersistedOffset = charOffset;
    _lastPersistAt = now;
    unawaited(_repository.saveBookmark(bookId, charOffset));
  }

  // ---- Settings (live + persisted, per-book) --------------------------------

  /// Flips the active reading palette between the remembered day palette and
  /// night (design-spec B.3 #1). Live + persisted per-book.
  Future<void> toggleDayNight() => _mutate((s) => s.toggleDayNight());

  /// Sets the active reading palette from the 3-way picker (design-spec B.4).
  Future<void> setPalette(ReadingPalette palette) =>
      _mutate((s) => s.withPalette(palette));

  /// Steps the font size up one notch (capped at `xxl`).
  Future<void> increaseFontSize() => _mutate((s) => s.stepFontUp());

  /// Steps the font size down one notch (floored at `xs`).
  Future<void> decreaseFontSize() => _mutate((s) => s.stepFontDown());

  /// Sets an explicit font-size step (the settings-sheet stepper dots).
  Future<void> setFontSizeStep(ReadingFontSizeStep step) =>
      _mutate((s) => s.copyWith(fontSizeStep: step));

  /// Sets an explicit family (the settings-sheet segmented control).
  Future<void> setFontFamily(ReadingFontFamily family) =>
      _mutate((s) => s.copyWith(fontFamily: family));

  /// Flips serif↔sans and flashes the transient confirmation label
  /// (design-spec B.3 #4).
  Future<void> toggleFamily() async {
    await _mutate((s) => s.toggleFamily());
    _flashFamilyLabel();
  }

  /// Flips the orientation lock (the actual `SystemChrome` apply is the page's;
  /// the cubit owns the persisted setting — design-spec B.3 #6).
  Future<void> toggleOrientationLock() =>
      _mutate((s) => s.toggleOrientationLock());

  /// Writes the current per-book selection as the **global default** for new
  /// books (design-spec B.4 "Use as default for new books"). Does not change the
  /// per-book row.
  Future<void> saveAsGlobalDefault() async {
    final current = state;
    if (current is! ReaderLoaded) return;
    await _settingsStore.saveGlobal(current.settings);
  }

  /// Applies [transform] to the live settings: emits the new settings
  /// **immediately** (live) and persists them as this book's per-book override
  /// (AC-R8). The watch stream will re-confirm them.
  Future<void> _mutate(
    ReaderSettings Function(ReaderSettings) transform,
  ) async {
    final current = state;
    final bookId = _bookId;
    if (current is! ReaderLoaded || bookId == null) return;
    final next = transform(current.settings);
    if (next == current.settings) return;
    emit(current.copyWith(settings: next));
    await _settingsStore.saveForBook(bookId, next);
  }

  void _flashFamilyLabel() {
    final current = state;
    if (current is! ReaderLoaded) return;
    emit(current.copyWith(familyLabelVisible: true));
    _familyLabelTimer?.cancel();
    _familyLabelTimer = Timer(const Duration(milliseconds: 1500), () {
      final s = state;
      if (s is ReaderLoaded) emit(s.copyWith(familyLabelVisible: false));
    });
  }

  // ---- Overlay --------------------------------------------------------------

  /// Toggles the tap-to-reveal controls overlay (AC-R9).
  void toggleOverlay() {
    final current = state;
    if (current is! ReaderLoaded) return;
    emit(current.copyWith(overlayVisible: !current.overlayVisible));
  }

  /// Hides the overlay (called on scroll start / back — design-spec B.1).
  void hideOverlay() {
    final current = state;
    if (current is ReaderLoaded && current.overlayVisible) {
      emit(current.copyWith(overlayVisible: false));
    }
  }

  // ---- Exit-commit / background (sp-r7) -------------------------------------

  /// The current furthest **confirmed** char offset (the monotonic read
  /// position; `0` until loaded). The exit-commit / tail-rule input.
  int get confirmedOffset => _tracker?.confirmedOffset ?? 0;

  /// The current **bookmark** char offset — the latest position incl. peeks
  /// (`0` until loaded). Drives the "skimmed ahead" Save branch.
  int get bookmarkOffset => _tracker?.bookmarkOffset ?? currentCharOffset;

  /// The 0-based synthetic page for [confirmedOffset] (the *Keep* page).
  int get confirmedPage => _pageForOffset(confirmedOffset);

  /// The 0-based synthetic page for [bookmarkOffset] (the *Save* page).
  int get bookmarkPage => _pageForOffset(bookmarkOffset);

  /// Whether the on-exit **Save/Keep dialog** should be shown: the reader
  /// skimmed *ahead* of confirmed progress (bookmark page > confirmed page) and
  /// stopped (AC-R14 / design-spec D.2). Call [prepareExit] first so the
  /// tracker's final dwell is settled. When `false`, the exit commits silently.
  bool get exitNeedsDialog => bookmarkPage > confirmedPage;

  int _pageForOffset(int offset) {
    final current = state;
    final totalChars = current is ReaderLoaded ? current.book.totalChars : 0;
    return SyntheticPages.pageForOffset(offset, totalChars: totalChars);
  }

  /// Settles the tracker's final dwell (so a long last read counts) and flushes
  /// the resume bookmark — WITHOUT committing. The reader UI calls this on back,
  /// then consults [exitNeedsDialog] to decide between a silent [commitOnExit]
  /// and the Save/Keep dialog.
  Future<void> prepareExit() async {
    _tracker?.settle(_clock());
    await flushBookmark();
  }

  /// Signals that the reader is exiting or backgrounding. Always flushes the
  /// resume bookmark and settles the tracker. On a **background**
  /// ([ReaderExitTrigger.background]) — where no dialog can be shown — it also
  /// commits confirmed progress silently (AC-R14 / TC-R7-EXIT-006). On a
  /// **back** the UI orchestrates the (possible) dialog then calls
  /// [commitOnExit], so this only prepares.
  Future<void> notifyExit({
    ReaderExitTrigger from = ReaderExitTrigger.back,
  }) async {
    await prepareExit();
    if (from == ReaderExitTrigger.background) {
      await commitOnExit(save: false);
    }
  }

  /// Commits the reader's progress **once** via the unchanged
  /// [BookRepository.updateCurrentPage] (the single clamp source — AC-NF5), and
  /// persists the confirmed char offset. Runs at most once per session (a
  /// second call — e.g. a back + background race — is a no-op; TC-R7-EXIT-005).
  ///
  ///  * `save == false` (**Keep**, the default) commits the **confirmed**
  ///    position; `save == true` (**Save**) commits the **bookmark** (the
  ///    skimmed-ahead page the user opted to count — AC-R14).
  ///  * **C3 tail rule:** if the chosen offset reaches `totalChars`
  ///    ([SyntheticPages.isFinishedAtOffset]) the committed page is
  ///    `totalPages` (so `finishedAt` sets); otherwise `pageForOffset(offset)`.
  ///
  /// Returns the [updateCurrentPage] [Result] (or `null` if not loaded / already
  /// committed). A failure is returned typed — the reader still exits cleanly
  /// (TC-R7-EXIT-007); never throws.
  Future<Result<int>?> commitOnExit({bool save = false}) async {
    final bookId = _bookId;
    final current = state;
    if (bookId == null || current is! ReaderLoaded || _committed) return null;
    _committed = true;

    final offset = save ? bookmarkOffset : confirmedOffset;
    final totalChars = current.book.totalChars;
    // C3 tail rule: a furthest position that reaches the end commits the LAST
    // page (totalPages) so finishedAt sets — never one short of finished.
    final page =
        SyntheticPages.isFinishedAtOffset(offset, totalChars: totalChars)
            ? current.totalPages
            : SyntheticPages.pageForOffset(offset, totalChars: totalChars);

    // Persist the confirmed offset alongside the engine write (the next session
    // restores it so progress stays monotonic — AC-R11). Best-effort: a bookmark
    // /confirmed write failure must not block the page commit.
    try {
      await _repository.saveConfirmedOffset(bookId, offset);
    } catch (_) {
      // swallow — the authoritative progress is the updateCurrentPage write.
    }

    // The unchanged atomic engine write: entry upsert + currentPage + finishedAt.
    return _bookRepository.updateCurrentPage(bookId, page, now: _clock());
  }

  /// Resets this book for a deliberate re-read (AC-R15) via the transactional
  /// [BookRepository.resetReadingProgress] — wipes its reading history and
  /// resets `currentPage` / `finishedAt` / both char offsets to the baseline.
  /// The reader UI gates this behind `confirmDestructive(...)` (design-spec
  /// D.1). On success the in-memory tracker + persisted-position throttle reset
  /// to the start, and the commit guard is set so a subsequent exit can't
  /// re-commit the now-stale progress. Returns the typed [Result].
  Future<Result<void>?> resetProgress() async {
    final bookId = _bookId;
    if (bookId == null) return null;
    final result = await _bookRepository.resetReadingProgress(bookId);
    if (result.isSuccess) {
      _tracker = ReadingTracker(dwellFloor: _dwellFloor);
      _lastPersistedOffset = 0;
      _committed = true; // nothing left to commit — it's back at baseline.
    }
    return result;
  }

  /// Forces the resume bookmark to persist at the current offset (bypasses the
  /// throttle) — used on exit/background.
  ///
  /// Best-effort: a DB-fault write (disk full / locked / corrupt) is swallowed
  /// so the on-exit flush can never throw out of [prepareExit] and block the
  /// pop (C-2 regression guard). The authoritative progress is the
  /// `updateCurrentPage` commit; a lost resume-bookmark write only forgoes the
  /// scroll-restore convenience, never traps the user nor crashes the exit.
  Future<void> flushBookmark() async {
    final bookId = _bookId;
    final current = state;
    if (bookId == null || current is! ReaderLoaded) return;
    _lastPersistedOffset = current.currentCharOffset;
    _lastPersistAt = _clock();
    try {
      await _repository.saveBookmark(bookId, current.currentCharOffset);
    } catch (_) {
      // swallow — a resume-bookmark write failure must not block the exit.
    }
  }

  @override
  Future<void> close() async {
    _familyLabelTimer?.cancel();
    // Fire-and-forget the subscription cancel + broadcast controller close.
    // Awaiting either is unnecessary here (a settings re-emit / a notification
    // stream — no data-loss concern) and deadlocks under a widget test's
    // FakeAsync zone, where the cancel/close-completion futures are only
    // delivered on a pumped frame. Both still detach cleanly.
    final sub = _settingsSub;
    if (sub != null) unawaited(sub.cancel());
    _settingsSub = null;
    unawaited(_pageChanges.close());
    return super.close();
  }
}

/// What triggered a reader exit/background signal (r7 seam metadata).
enum ReaderExitTrigger {
  /// The user tapped back / popped the route.
  back,

  /// The OS backgrounded the app (`AppLifecycleState.paused`).
  background,
}
