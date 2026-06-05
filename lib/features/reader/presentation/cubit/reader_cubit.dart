import 'dart:async';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/fb2/fb2_parser.dart';
import '../../../../core/fb2/synthetic_pages.dart';
import '../../../../core/theme/reading_theme.dart';
import '../../../../core/utils/failures.dart';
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
/// **r7 seam.** It surfaces [currentCharOffset] / [currentPage] and emits
/// [ReaderPageChange] events on [pageChanges] (with [ReaderPageChange.isJump]
/// true for TOC/go-to, false for scroll). r7 subscribes to that stream + calls
/// [notifyExit] on close/background to attach the dwell tracker + exit-commit;
/// r6 implements **none** of the confirmed-progress/dwell/commit logic.
class ReaderCubit extends Cubit<ReaderState> {
  ReaderCubit({
    required ReaderRepository repository,
    required ReaderSettingsStore settingsStore,
    Fb2ParseRunner parseRunner = isolateParseFb2,
    DateTime Function() clock = DateTime.now,
    Duration parseTimeout = const Duration(seconds: 20),
    Duration bookmarkThrottle = const Duration(seconds: 3),
  })  : _repository = repository,
        _settingsStore = settingsStore,
        _parseRunner = parseRunner,
        _clock = clock,
        _parseTimeout = parseTimeout,
        _bookmarkThrottle = bookmarkThrottle,
        super(const ReaderLoading());

  final ReaderRepository _repository;
  final ReaderSettingsStore _settingsStore;
  final Fb2ParseRunner _parseRunner;

  /// The injected "now" seam — drives the bookmark-persist throttle so tests
  /// advance a fake clock deterministically (no wall-clock waits).
  final DateTime Function() _clock;

  final Duration _parseTimeout;
  final Duration _bookmarkThrottle;

  /// The r7 seam: visible-page-change notifications (scroll + jumps). Broadcast
  /// so r7 can attach without consuming r6's own use.
  final StreamController<ReaderPageChange> _pageChanges =
      StreamController<ReaderPageChange>.broadcast();

  /// The r7-facing stream of [ReaderPageChange]s (AC-R13). r7 subscribes here.
  Stream<ReaderPageChange> get pageChanges => _pageChanges.stream;

  StreamSubscription<ReaderSettings>? _settingsSub;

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

    // r7 seam: notify on every visible-page change (carry the jump flag).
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

  // ---- r7 seam: exit / background -------------------------------------------

  /// Signals that the reader is exiting or backgrounding (the r7 hook). r6 only
  /// flushes the resume bookmark to its latest position; **r7** attaches the
  /// confirmed-progress commit + the conditional Save/Keep dialog here. [from]
  /// records the trigger (back vs lifecycle) for r7.
  Future<void> notifyExit({ReaderExitTrigger from = ReaderExitTrigger.back}) =>
      flushBookmark();

  /// Forces the resume bookmark to persist at the current offset (bypasses the
  /// throttle) — used on exit/background.
  Future<void> flushBookmark() async {
    final bookId = _bookId;
    final current = state;
    if (bookId == null || current is! ReaderLoaded) return;
    _lastPersistedOffset = current.currentCharOffset;
    _lastPersistAt = _clock();
    await _repository.saveBookmark(bookId, current.currentCharOffset);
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
