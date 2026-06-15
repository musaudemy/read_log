import 'dart:async';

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
import '../../domain/bookmarks_repository.dart';
import '../../domain/highlight.dart';
import '../../domain/reader_action.dart';
import '../../domain/reader_book.dart';
import '../../domain/reader_controls_config.dart';
import '../../domain/reader_controls_store.dart';
import '../../domain/reader_page_change.dart';
import '../../domain/reader_repository.dart';
import '../../domain/reader_settings.dart';
import '../../domain/reader_settings_store.dart';
import '../../domain/user_bookmark.dart';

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
    required ReaderControlsStore controlsStore,
    required BookRepository bookRepository,
    required BookmarksRepository bookmarksRepository,
    Fb2ParseRunner parseRunner = isolateParseFb2,
    DateTime Function() clock = DateTime.now,
    Duration parseTimeout = const Duration(seconds: 20),
    Duration bookmarkThrottle = const Duration(seconds: 3),
    Duration dwellFloor = kReadingDwellFloor,
  })  : _repository = repository,
        _settingsStore = settingsStore,
        _controlsStore = controlsStore,
        _bookRepository = bookRepository,
        _bookmarksRepository = bookmarksRepository,
        _parseRunner = parseRunner,
        _clock = clock,
        _parseTimeout = parseTimeout,
        _bookmarkThrottle = bookmarkThrottle,
        _dwellFloor = dwellFloor,
        super(const ReaderLoading());

  final ReaderRepository _repository;
  final ReaderSettingsStore _settingsStore;

  /// The **global** reading-controls config seam (Epic A / ADR-A2) — separate
  /// from the per-book [_settingsStore]. Interface-typed (a concrete import here
  /// would fail the store-interface grep, TC-A-GREP-002). Drives the volume/tap
  /// action maps + the brightness dimmer.
  final ReaderControlsStore _controlsStore;

  /// The books write-path interface (AC-R19): the exit-commit calls its
  /// **unchanged** [BookRepository.updateCurrentPage] (the single clamp source).
  final BookRepository _bookRepository;

  /// The bookmarks + highlights persistence seam (Epic C / ADR-C2/C3) —
  /// interface-typed (a concrete import here would fail the bookmarks-interface
  /// grep, TC-C-GREP-003). It writes ONLY the bookmarks/highlights tables, never
  /// `Books.bookmarkOffset`/`confirmedOffset` (AC-C7): creating/deleting/jumping a
  /// bookmark or highlight can never disturb resume/progress.
  final BookmarksRepository _bookmarksRepository;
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

  /// **Jump requests** (char offsets) the *view* must scroll to — the imperative
  /// half of [jumpToOffset] / [goToPage] (R-B). [jumpToOffset] updates the logical
  /// position (bookmark-only, `isJump`) AND emits the target offset here so the
  /// page can run the actual `itemScrollController.scrollTo(index:…)` (TOC tap —
  /// AC-2D; go-to-page — Task 5). Broadcast (the page may subscribe + tests may
  /// observe); closed in [close]. The page guards the scroll with its
  /// `_programmaticJump` flag so the landing never advances confirmed progress.
  final StreamController<int> _jumpRequests = StreamController<int>.broadcast();

  /// The stream of jump-target char offsets (AC-2D / R-B). Subscribe here.
  Stream<int> get jumpRequests => _jumpRequests.stream;

  StreamSubscription<ReaderSettings>? _settingsSub;

  /// The live global controls subscription (mirrors [_settingsSub]): re-emits the
  /// loaded state whenever the config row changes (e.g. a brightness step or a
  /// tap-map edit from the settings sheet). Cancelled + re-subscribed per [open].
  StreamSubscription<ReaderControlsConfig>? _controlsSub;

  /// The live bookmarks subscription (Epic C / S1): re-emits the loaded state
  /// whenever this book's bookmark list changes (an add/delete drives the sheet
  /// + the create-bookmark affordance live). Cancelled + re-subscribed per [open]
  /// (mirrors [_settingsSub]/[_controlsSub]).
  StreamSubscription<List<UserBookmark>>? _bookmarksSub;

  /// The live highlights subscription (Epic C / S1): re-emits the loaded state
  /// whenever this book's highlight list changes. The latest list also drives the
  /// derived [lastUsedColorId]. Cancelled + re-subscribed per [open].
  StreamSubscription<List<Highlight>>? _highlightsSub;

  /// The latest controls config seen on [_controlsSub] — the seed for [open]'s
  /// [ReaderLoaded.controls] (so a re-open before the first watch tick still has
  /// a non-null config) and the base for the brightness-step write-through.
  /// Defaults until the first emission.
  ReaderControlsConfig _controls = ReaderControlsConfig.defaults();

  /// The latest highlight list seen on [_highlightsSub] — backs the derived
  /// [lastUsedColorId] (the most-recent highlight's color). Empty until the first
  /// emission; reset per [open] so a second book never inherits the first's.
  List<Highlight> _highlights = const [];

  /// The pure dwell/monotonic-progress tracker — created on [open] seeded from
  /// the book's persisted confirmed/bookmark offsets. `null` until loaded.
  ReadingTracker? _tracker;

  /// Whether the exit-commit has already run for this session — so a back +
  /// background race commits **exactly once** (TC-R7-EXIT-005).
  bool _committed = false;

  /// The bookmark offset the session was **seeded** with on [open] (the
  /// persisted resume position). The bare-open dialog guard (R-C / AC-2E)
  /// compares against this: programmatic restore lands the bookmark back at the
  /// seed (no advance), so it can't, by itself, arm the Save/Keep dialog.
  int _seededBookmarkOffset = 0;

  /// Whether the bookmark advanced **above [_seededBookmarkOffset] by a real
  /// user action this session** (R-C / AC-2E + BUG D part 1). Armed in
  /// [_updatePosition] when the position moves strictly past the seed — by a
  /// normal scroll OR by a **deliberate forward jump** (go-to-page /
  /// bookmark/highlight jump), both of which are real skim-ahead interactions.
  /// The seeded programmatic restore lands AT the seed (not past it) and a
  /// backward jump lands below it, so neither arms this. [exitNeedsDialog]
  /// requires this so an open→back with no forward advance shows NO dialog even
  /// when the persisted bookmark > confirmed.
  bool _bookmarkAdvancedByUser = false;

  /// The book's prior persisted `currentPage` at [open] — input to the R-D
  /// commit tripwire only (regression insurance; not part of any commit math).
  int _priorCurrentPage = 0;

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
    // Clear the prior book's highlight cache (the lastUsedColorId seed) until
    // this book's watch stream ticks — a fresh open must not inherit it.
    _highlights = const [];
    // R-C / AC-2E: remember the seeded bookmark + arm the "user advanced it"
    // flag false, so a bare open→back (or a programmatic restore back to the
    // seed) can't trip the Save/Keep dialog. R-D: remember the page the book
    // already sits on (its restored bookmark page) for the commit tripwire.
    _seededBookmarkOffset = book.bookmarkOffset;
    _bookmarkAdvancedByUser = false;
    // The page the book already sits on, derived with the SAME C3 tail rule the
    // commit uses (a finished-at-`totalChars` book → `totalPages`, not the
    // `pageForOffset` clamp at `totalPages-1`). Without the tail rule, re-opening
    // a *finished* book and exiting would commit `totalPages` while this prior
    // stayed `totalPages-1`, falsely tripping the R-D tripwire on a legitimate
    // monotonic re-read (AC-R11 — reader_exit_integration "re-reading earlier
    // pages adds 0").
    _priorCurrentPage = SyntheticPages.isFinishedAtOffset(
      book.confirmedOffset,
      totalChars: book.totalChars,
    )
        ? totalPages
        : SyntheticPages.pageForOffset(
            book.confirmedOffset,
            totalChars: book.totalChars,
          );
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
        controls: _controls,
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

    // Live global controls (Epic A): the FIRST emission lazily materialises +
    // yields the default row; later emissions reflect a brightness step / tap-map
    // edit. Keep the latest config (the brightness-step base + the next-open seed)
    // and re-emit the loaded state so the scrim/maps update with no extra plumbing.
    await _controlsSub?.cancel();
    _controlsSub = _controlsStore.watch().listen((c) {
      _controls = c;
      final current = state;
      if (current is ReaderLoaded) {
        emit(current.copyWith(controls: c));
      }
    });

    // Live bookmarks + highlights (Epic C / S1): re-emit the loaded state on
    // every add/delete so the sheet + bar reflect the change with no re-open.
    // Cancelled + re-subscribed per open (no stacking when a second book opens).
    await _bookmarksSub?.cancel();
    _bookmarksSub = _bookmarksRepository.watchBookmarks(bookId).listen((list) {
      final current = state;
      if (current is ReaderLoaded) emit(current.copyWith(bookmarks: list));
    });
    await _highlightsSub?.cancel();
    _highlightsSub =
        _bookmarksRepository.watchHighlights(bookId).listen((list) {
      _highlights = list;
      final current = state;
      if (current is ReaderLoaded) emit(current.copyWith(highlights: list));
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
  /// updates the logical page, persists the bookmark, emits a **jump**
  /// [ReaderPageChange] so r7 moves the bookmark only — never confirmed
  /// progress (AC-R13/2B) — AND emits the target on [jumpRequests] so the view
  /// actually scrolls the canvas there (AC-2D). The clamp mirrors the page math.
  void jumpToOffset(int charOffset) {
    final current = state;
    final clamped = charOffset < 0 ? 0 : charOffset;
    _updatePosition(clamped, isJump: true, forceBookmark: true);
    // Drive the view's imperative scroll only while loaded (the page is mounted
    // and subscribed). The landing is recorded above as a jump, so the page's
    // `_programmaticJump` guard suppresses the resulting position report (R-B).
    if (current is ReaderLoaded) _jumpRequests.add(clamped);
  }

  /// Jumps to a 0-based synthetic [zeroBasedPage] (the settings "Go to page" —
  /// Task 5 / AC-5): clamps to `[0, totalPages-1]`, resolves the page's start
  /// offset via [SyntheticPages.offsetForPage], then takes the **jump** path
  /// ([jumpToOffset]) — bookmark-only, emits a [jumpRequests], never advances
  /// confirmed progress (so jumping to the last page can't auto-finish — the
  /// C3 tail rule only fires for a *confirmed* offset, not a jump landing).
  void goToPage(int zeroBasedPage) {
    final current = state;
    if (current is! ReaderLoaded) return;
    final lastPage = current.totalPages - 1;
    final page = zeroBasedPage < 0
        ? 0
        : (zeroBasedPage > lastPage ? lastPage : zeroBasedPage);
    jumpToOffset(SyntheticPages.offsetForPage(page));
  }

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

    // R-C / AC-2E + BUG D part 1: a real user advance that pushes the bookmark
    // ABOVE the seeded resume position arms the bare-open Save/Keep dialog —
    // whether by a normal SCROLL or by a DELIBERATE forward JUMP (go-to-page /
    // a bookmark/highlight jump). A deliberate jump past read content IS a real
    // interaction that skimmed ahead, so it must offer Save/Keep on exit rather
    // than silently committing (the BUG D part-1 defect was gating this on
    // `!isJump`, so a forward jump never armed the dialog).
    //
    // The seeded programmatic RESTORE on open lands the bookmark back AT the
    // seed (`clamped == _seededBookmarkOffset`, not strictly greater), so it
    // still does NOT arm — preserving AC-2E (a bare open→back shows no dialog).
    // A jump to at/below the seed (a backward navigation) is likewise not an
    // advance, so it does not arm.
    if (clamped > _seededBookmarkOffset) {
      _bookmarkAdvancedByUser = true;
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

  /// Sets an explicit family (the settings-sheet segmented control). Flashes the
  /// transient serif/sans confirmation label (re-homed onto the single top bar
  /// in Epic A / A5) when the family actually changes, so the family control —
  /// which now lives only in the settings sheet — still drives the flash.
  Future<void> setFontFamily(ReadingFontFamily family) async {
    final current = state;
    final changed =
        current is ReaderLoaded && current.settings.fontFamily != family;
    await _mutate((s) => s.copyWith(fontFamily: family));
    if (changed) _flashFamilyLabel();
  }

  /// Sets the forced screen orientation (the settings-sheet 3-way control). The
  /// actual `SystemChrome.setPreferredOrientations` apply is the page's; the
  /// cubit owns the **persisted per-book** setting (reader-fixes Task 7 / AC-7A).
  Future<void> setOrientation(ReaderOrientation orientation) =>
      _mutate((s) => s.withOrientation(orientation));

  /// Sets the reading side margin (the settings-sheet 4-way control —
  /// reader-polish-2 AC-P3). Live + persisted **per-book** via [_mutate] (the
  /// page reads `settings.readingMargin` for the body's horizontal padding,
  /// none→0 by default — AC-P4).
  Future<void> setMargin(ReadingMargin margin) =>
      _mutate((s) => s.withMargin(margin));

  /// Sets the body **font weight** (the settings-panel 4-way control —
  /// reader-display-2). Live + persisted **per-book** via [_mutate]; the node
  /// view reads `settings.fontWeight` as the body base weight.
  Future<void> setFontWeight(ReadingFontWeight weight) =>
      _mutate((s) => s.withFontWeight(weight));

  /// Sets the body **line spacing** (the settings-panel 4-way control —
  /// reader-display-2). Live + persisted **per-book** via [_mutate]; the node
  /// view reads `settings.lineSpacing` as the body line-height.
  Future<void> setLineSpacing(ReadingLineSpacing spacing) =>
      _mutate((s) => s.withLineSpacing(spacing));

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

  // ---- Brightness (global config — Epic A / A0c / A4) -----------------------

  /// One notch of the in-app brightness dimmer (Epic A / A4). A single home for
  /// the step magnitude so the up/down steps are symmetric.
  static const double kBrightnessStep = 0.15;

  /// Steps the global brightness **up** one [kBrightnessStep] notch (toward
  /// `1.0` = no dim), clamped by the config (≤ [ReaderControlsConfig.brightnessMax])
  /// and persisted through the controls store; the `watch()` re-emit updates the
  /// scrim. No-op until loaded. Global (not per-book) by design (ADR-A2).
  Future<void> stepBrightnessUp() => _stepBrightness(kBrightnessStep);

  /// Steps the global brightness **down** one [kBrightnessStep] notch (toward the
  /// [ReaderControlsConfig.brightnessMin] floor); the config clamps so it never
  /// dips below 0.15 (anti-lock-out — AC-A4). Persisted; `watch()` re-emits.
  Future<void> stepBrightnessDown() => _stepBrightness(-kBrightnessStep);

  /// Sets the global brightness to [value] directly (the settings-sheet slider).
  /// The config clamps to `[0.15, 1.0]`; the watch re-emit updates the scrim. A
  /// no-op when the (clamped) value is unchanged. Global, not per-book (ADR-A2).
  Future<void> setBrightness(double value) async {
    final next = _controls.copyWith(brightness: value);
    if (next.brightness == _controls.brightness) return;
    await _controlsStore.save(next);
  }

  /// Applies a signed brightness [delta] to the current config and saves it. The
  /// floor/ceiling live in [ReaderControlsConfig] (the single clamp home), so a
  /// repeated step at the boundary is an idempotent no-op write. The watch stream
  /// re-confirms the new config (which updates the scrim live).
  Future<void> _stepBrightness(double delta) async =>
      setBrightness(_controls.brightness + delta);

  // ---- Volume keys (global config — Epic A / A1) ----------------------------

  /// Sets the volume-keys master switch (Epic A / A1) and persists it through the
  /// controls store; the `watch()` re-emit updates [ReaderLoaded.controls] so the
  /// volume-key handler reads the live value. A no-op when unchanged. Global, not
  /// per-book (ADR-A2) — mirrors [setBrightness].
  Future<void> setVolumeKeysEnabled(bool enabled) async {
    if (enabled == _controls.volumeKeysEnabled) return;
    await _controlsStore.save(_controls.copyWith(volumeKeysEnabled: enabled));
  }

  /// Sets the action volume-**up** runs (Epic A / A1) and persists it. The watch
  /// re-emit makes the volume-key handler dispatch the new action. A no-op when
  /// unchanged. Global (ADR-A2).
  Future<void> setVolumeUpAction(ReaderAction action) async {
    if (action == _controls.volumeUpAction) return;
    await _controlsStore.save(_controls.copyWith(volumeUpAction: action));
  }

  /// Sets the action volume-**down** runs (Epic A / A1) and persists it. The
  /// watch re-emit makes the volume-key handler dispatch the new action. A no-op
  /// when unchanged. Global (ADR-A2).
  Future<void> setVolumeDownAction(ReaderAction action) async {
    if (action == _controls.volumeDownAction) return;
    await _controlsStore.save(_controls.copyWith(volumeDownAction: action));
  }

  // ---- Tap zones (global config — Epic A / A2) ------------------------------

  /// Persists the tap-zone action maps (Epic A / A2 / AC-A2a) — the tap-zone
  /// editor's **Done**. Writes the two row-major lists through the controls
  /// store (global, not per-book — ADR-A2); the `watch()` re-emit makes the
  /// runtime tap dispatch pick up the new maps live. A no-op when unchanged.
  ///
  /// Both lists must already be length `cols * rows` for the current grid (the
  /// editor builds them off [ReaderControlsConfig.defaults] / a [copyWith], so
  /// this is guaranteed) — asserted in debug so a mis-sized map can never be
  /// persisted (which would mis-index every cell at runtime). Mirrors the
  /// brightness/volume write-through.
  Future<void> setTapMaps(
    List<ReaderAction> single,
    List<ReaderAction> double,
  ) async {
    final expected = _controls.cellCount;
    assert(
      single.length == expected && double.length == expected,
      'setTapMaps: both maps must be length $expected (cols*rows) for the '
      'current grid — got single=${single.length}, double=${double.length}.',
    );
    if (single.length != expected || double.length != expected) return;
    final next = _controls.copyWith(
      tapSingleActions: single,
      tapDoubleActions: double,
    );
    if (next == _controls) return;
    await _controlsStore.save(next);
  }

  // ---- Text selection (opt-in transient mode — Task 1 / AC-1B/1C) -----------

  /// Enters the opt-in **text-selection mode** (AC-1B): the canvas wraps its
  /// `Text.rich` body in a `SelectionArea` (so a drag selects + copy works) and
  /// the tap-to-reveal canvas tap is disabled. Also hides the overlay (the
  /// action is invoked from it). Transient — never persisted.
  void enterSelectionMode() {
    final current = state;
    if (current is! ReaderLoaded || current.selectionMode) return;
    emit(current.copyWith(selectionMode: true, overlayVisible: false));
  }

  /// Exits text-selection mode (AC-1C) — system/gesture back calls this *instead*
  /// of running the exit-commit while the mode is active, returning the reader to
  /// normal reading (the back does NOT pop the reader; see `reader_page.dart`).
  void exitSelectionMode() {
    final current = state;
    if (current is! ReaderLoaded || !current.selectionMode) return;
    emit(current.copyWith(selectionMode: false));
  }

  // ---- Bookmarks + highlights (Epic C / S1) ---------------------------------
  //
  // CONTRACT (AC-C7): NONE of these touch `Books.bookmarkOffset` /
  // `confirmedOffset` / `updateCurrentPage` / `ProgressEngine`. They write only
  // the bookmarks/highlights tables (via `_bookmarksRepository`); a jump reuses
  // the existing `jumpToOffset` seam (`isJump: true`, the `_programmaticJump`
  // guard on the page) so a bookmark/highlight jump can NEVER advance confirmed
  // progress. Epic C adds no new progress math.

  /// The longest a selection snippet is kept as a bookmark/label before being
  /// elided. Keeps a long selection from making an unwieldy sheet label.
  static const int _kSnippetLabelMax = 60;

  /// Bookmarks the **current page** (AC-C1): inserts a bookmark at the current
  /// furthest-visible char offset, auto-labelled `"Page N"` (1-based — the same
  /// number shown in the page badge, `currentPage + 1`). No-op until loaded.
  Future<void> bookmarkCurrentPage() async {
    final bookId = _bookId;
    final current = state;
    if (bookId == null || current is! ReaderLoaded) return;
    await _bookmarksRepository.addBookmark(
      bookId,
      current.currentCharOffset,
      'Page ${current.currentPage + 1}',
      _clock(),
    );
  }

  /// Bookmarks a **selection** (AC-C3): inserts a bookmark at the selection
  /// **start** [charOffset], auto-labelled with the trimmed [snippet]. A blank
  /// snippet (an empty/collapsed selection) is a no-op so the bar's guard and the
  /// cubit agree (TC-C-CUBIT-005). No-op until loaded.
  Future<void> bookmarkSelection(int charOffset, String snippet) async {
    final bookId = _bookId;
    final current = state;
    if (bookId == null || current is! ReaderLoaded) return;
    final label = _snippetLabel(snippet);
    if (label.isEmpty) return;
    await _bookmarksRepository.addBookmark(bookId, charOffset, label, _clock());
  }

  /// Adds a **highlight** over `[start, end)` with palette [colorId] and the
  /// highlighted [snippet] (AC-C2). A collapsed/empty range (`start >= end`) is a
  /// no-op (TC-C-CUBIT-005). No-op until loaded.
  Future<void> addHighlight(
    int start,
    int end,
    int colorId,
    String snippet,
  ) async {
    final bookId = _bookId;
    final current = state;
    if (bookId == null || current is! ReaderLoaded) return;
    if (start >= end) return;
    await _bookmarksRepository.addHighlight(
      bookId,
      start,
      end,
      colorId,
      snippet,
      _clock(),
    );
  }

  /// Deletes the bookmark with [id] (AC-C6) — the live watch re-emit drops it.
  Future<void> deleteBookmark(int id) =>
      _bookmarksRepository.deleteBookmark(id);

  /// Deletes the highlight with [id] (AC-C6).
  Future<void> deleteHighlight(int id) =>
      _bookmarksRepository.deleteHighlight(id);

  /// Jumps to [bookmark]'s offset (AC-C1/C3) — reuses the [jumpToOffset] seam, so
  /// it is bookmark-only navigation that NEVER advances confirmed progress
  /// (identical semantics to a TOC jump; AC-C7).
  void jumpToBookmark(UserBookmark bookmark) =>
      jumpToOffset(bookmark.charOffset);

  /// Jumps to [highlight]'s **start** offset (AC-C6) — reuses [jumpToOffset]
  /// (navigation only, never confirms).
  void jumpToHighlight(Highlight highlight) =>
      jumpToOffset(highlight.startOffset);

  /// The **last-used highlight color** (ADR-C4): the [Highlight.colorId] of the
  /// most-recently-created highlight (max `createdAt`), or [kDefaultHighlightColorId]
  /// (yellow) when there is none. **Derived** from the live list — there is NO
  /// persisted column for it. The bar's "tap = last-used color" reads this.
  int get lastUsedColorId {
    if (_highlights.isEmpty) return kDefaultHighlightColorId;
    var latest = _highlights.first;
    for (final h in _highlights.skip(1)) {
      if (h.createdAt.isAfter(latest.createdAt)) latest = h;
    }
    return latest.colorId;
  }

  /// Trims a selection [snippet] to a single-line label capped at
  /// [_kSnippetLabelMax] chars (with an ellipsis), for a bookmark auto-label.
  String _snippetLabel(String snippet) {
    final collapsed = snippet.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= _kSnippetLabelMax) return collapsed;
    return '${collapsed.substring(0, _kSnippetLabelMax).trimRight()}…';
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
  ///
  /// **R-C / AC-2E:** it ALSO requires that the bookmark advanced past the seed
  /// **by a real user scroll this session** ([_bookmarkAdvancedByUser]). The
  /// persisted `bookmark > confirmed` at open (a normal resume) or a
  /// programmatic restore/jump must NOT, on its own, nag — only an actual
  /// skim-ahead does. So open→back with no scrolling shows no dialog.
  bool get exitNeedsDialog =>
      _bookmarkAdvancedByUser && bookmarkPage > confirmedPage;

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

    // R-D tripwire (regression insurance — this is the exact path that ate user
    // progress): the committed page leapt ABOVE the book's prior page WITHOUT a
    // real confirmed advance this session. A `save:true` (Save) commit legitimately
    // jumps to the skimmed bookmark, so it is excluded; a `save:false` (Keep)
    // commit must never exceed the prior page unless the tracker actually confirmed
    // forward. Cheap, debug-only — it must NEVER trip in the corrupt-regression
    // tests (TC-NAV-CORRUPT-*).
    final confirmedAdvanced = confirmedOffset > current.book.confirmedOffset;
    if (!save && page > _priorCurrentPage && !confirmedAdvanced) {
      assert(
        false,
        'ReaderCubit.commitOnExit tripwire: committed page $page exceeds prior '
        'currentPage $_priorCurrentPage with no confirmed advance this session '
        '(bookId=$bookId). This is the navigation-corruption regression (AC-2A).',
      );
      debugPrint(
        'ReaderCubit.commitOnExit WARNING: page $page > prior $_priorCurrentPage '
        'with no confirmed advance (bookId=$bookId) — suspected nav corruption.',
      );
    }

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
      _seededBookmarkOffset = 0;
      _bookmarkAdvancedByUser = false;
      _priorCurrentPage = 0;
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
    final controlsSub = _controlsSub;
    if (controlsSub != null) unawaited(controlsSub.cancel());
    _controlsSub = null;
    final bookmarksSub = _bookmarksSub;
    if (bookmarksSub != null) unawaited(bookmarksSub.cancel());
    _bookmarksSub = null;
    final highlightsSub = _highlightsSub;
    if (highlightsSub != null) unawaited(highlightsSub.cancel());
    _highlightsSub = null;
    unawaited(_pageChanges.close());
    unawaited(_jumpRequests.close());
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
