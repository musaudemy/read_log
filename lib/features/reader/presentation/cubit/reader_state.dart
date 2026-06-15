part of 'reader_cubit.dart';

/// The kind of unrecoverable reader-open failure (drives the message; AC-R7 /
/// AC-PARSE-ROBUST / sp-r3 missing-file).
enum ReaderErrorKind {
  /// The backing FB2 file is gone (deleted out-of-band / legacy no-file book).
  missingFile,

  /// The FB2 could not be parsed in time, threw a parse error, or the book row
  /// is gone — a friendly, XML-free failure.
  parseFailed,
}

/// The [ReaderCubit] state (sealed so the UI switches exhaustively; every
/// variant is [Equatable] — project convention).
sealed class ReaderState extends Equatable {
  const ReaderState();

  @override
  List<Object?> get props => [];
}

/// Loading: the book is being read + parsed off the UI thread (the loading
/// canvas shows meanwhile).
final class ReaderLoading extends ReaderState {
  const ReaderLoading();
}

/// Loaded: the parsed document + the live reading settings + the current
/// position (char offset → synthetic page) + the overlay visibility.
final class ReaderLoaded extends ReaderState {
  const ReaderLoaded({
    required this.book,
    required this.document,
    required this.settings,
    required this.controls,
    required this.currentCharOffset,
    required this.currentPage,
    required this.totalPages,
    required this.overlayVisible,
    required this.familyLabelVisible,
    this.selectionMode = false,
    this.bookmarks = const [],
    this.highlights = const [],
  });

  /// The book identity (title/author for the overlay top bar).
  final ReaderBook book;

  /// The parsed FB2 document (the lazy node builder reads `document.nodes`).
  final Fb2Document document;

  /// The live reading settings (palette/family/size/orientation) — design tokens.
  /// **Per-book** (global default + per-book override) — distinct from [controls].
  final ReaderSettings settings;

  /// The live **global** reading-controls config (Epic A): the volume/tap action
  /// maps + the brightness dimmer. SEPARATE from the per-book [settings] (ADR-A2:
  /// controls are global-only). Drives the brightness scrim opacity
  /// (`1.0 - controls.brightness`) and the input-surface dispatch.
  final ReaderControlsConfig controls;

  /// The current furthest-visible char offset (the r7 seam surface + bookmark).
  final int currentCharOffset;

  /// The 0-based synthetic page for [currentCharOffset].
  final int currentPage;

  /// Total synthetic pages (`SyntheticPages.totalPages(totalChars)`).
  final int totalPages;

  /// Whether the tap-to-reveal controls overlay is shown (AC-R9).
  final bool overlayVisible;

  /// Whether the transient "Serif/Sans" confirmation label is showing (the
  /// glyph change for the family toggle is subtle — design-spec B.3 #4).
  final bool familyLabelVisible;

  /// Whether the **opt-in text-selection mode** is active (Task 1 / AC-1B).
  /// Transient (never persisted): entered from the overlay "Select text" action,
  /// exited by system/gesture back. While true the canvas wraps its body in a
  /// `SelectionArea` (the `Text.rich` nodes become selectable) and the
  /// tap-to-reveal canvas tap is disabled so a drag selects instead of toggling
  /// the overlay (AC-1A/1C).
  final bool selectionMode;

  /// This book's user **bookmarks** (Epic C / S1), ordered by char offset — the
  /// live watch-stream surface that drives the bookmarks sheet + the bar. Empty
  /// until the first watch tick (and for a book with none).
  final List<UserBookmark> bookmarks;

  /// This book's **highlights** (Epic C / S1), ordered by start offset — drives
  /// the sheet's Highlights section and (later) the colored-background render.
  final List<Highlight> highlights;

  /// The 1-based page number for display (`p.X / N`).
  int get displayPage => currentPage + 1;

  ReaderLoaded copyWith({
    ReaderBook? book,
    Fb2Document? document,
    ReaderSettings? settings,
    ReaderControlsConfig? controls,
    int? currentCharOffset,
    int? currentPage,
    int? totalPages,
    bool? overlayVisible,
    bool? familyLabelVisible,
    bool? selectionMode,
    List<UserBookmark>? bookmarks,
    List<Highlight>? highlights,
  }) =>
      ReaderLoaded(
        book: book ?? this.book,
        document: document ?? this.document,
        settings: settings ?? this.settings,
        controls: controls ?? this.controls,
        currentCharOffset: currentCharOffset ?? this.currentCharOffset,
        currentPage: currentPage ?? this.currentPage,
        totalPages: totalPages ?? this.totalPages,
        overlayVisible: overlayVisible ?? this.overlayVisible,
        familyLabelVisible: familyLabelVisible ?? this.familyLabelVisible,
        selectionMode: selectionMode ?? this.selectionMode,
        bookmarks: bookmarks ?? this.bookmarks,
        highlights: highlights ?? this.highlights,
      );

  @override
  List<Object?> get props => [
        book,
        document,
        settings,
        controls,
        currentCharOffset,
        currentPage,
        totalPages,
        overlayVisible,
        familyLabelVisible,
        selectionMode,
        bookmarks,
        highlights,
      ];
}

/// Error: the reader could not open the book (file missing or parse failed).
final class ReaderError extends ReaderState {
  const ReaderError({required this.kind, required this.message});

  /// The failure category (distinguishes missing-file vs parse-failed copy).
  final ReaderErrorKind kind;

  /// The friendly, XML-free message to show on the reading-background error UI.
  final String message;

  @override
  List<Object?> get props => [kind, message];
}
