import 'dart:math' as math;

/// The **synthetic-page engine** (ADR-2): a pure, deterministic, device-
/// independent mapping between a character **offset** in a book and a synthetic
/// **page** number.
///
/// No Flutter / Drift import — it mirrors `ProgressEngine`'s framework-free
/// discipline and is the single home of the offset↔page math. A "page" for
/// reflowable FB2 is **not** a layout artifact (that would shift with font /
/// screen / orientation); it is a content-stable unit of [pageSize] characters,
/// so `pageForOffset` returns the **same** page for the same file on every
/// device and run (AC-R10). Stored reading positions are CHAR OFFSETS (C4/L7),
/// so retuning [pageSize] never invalidates a saved position — only its derived
/// page label changes.
///
/// Contract r7 relies on: a book is **finished** when the furthest *confirmed*
/// char offset reaches [Fb2DocChars-equivalent] `totalChars` — see
/// [isFinishedAtOffset] (do not infer "finished" from floor/ceil coinciding at
/// the tail; C3/L6).
abstract final class SyntheticPages {
  const SyntheticPages._();

  /// The synthetic-page char unit (≈ a comfortable phone page of body text).
  ///
  /// A **tunable named constant** (Q2 / ADR-2). Changing it re-labels pages but
  /// never invalidates a stored char offset, because positions are persisted as
  /// offsets, not pages (C4). Tuned 2026-06-16 from 1500 → **2285** so the page
  /// count tracks mainstream readers (a book that read 329 pp at 1500 reads ~216 pp
  /// at 2285, ≈ what other apps report).
  static const int pageSize = 2285;

  /// Total synthetic pages for a book of [totalChars] characters.
  ///
  /// `ceil(totalChars / pageSize)`, with the **empty-book floor**: a 0-char book
  /// (or any `totalChars <= 0`) has **`totalPages == 1`**, never `0` — the reader
  /// always opens on a single (empty) page and there is no divide-by-zero
  /// (TC-R2-PAGE-008; micro-plan "empty/0-char book → totalPages ≥ 1").
  static int totalPages(int totalChars) {
    if (totalChars <= 0) return 1;
    return (totalChars + pageSize - 1) ~/ pageSize;
  }

  /// The 0-based page index containing char [offset].
  ///
  /// `floor(offset / pageSize)`, then **clamped** to `[0, totalPages-1]` so an
  /// end-of-book offset equal to `totalChars` (a legal "furthest read" position,
  /// e.g. `offset == 3000` with `totalChars == 3000`) maps to the **last** page
  /// rather than one past it (preserves the `0 ≤ page ≤ totalPages-1` invariant
  /// — TC-R2-PAGE-PROP-001). A negative offset clamps to page 0.
  static int pageForOffset(int offset, {required int totalChars}) {
    final lastPage = totalPages(totalChars) - 1;
    if (offset <= 0) return 0;
    final raw = offset ~/ pageSize;
    return math.min(raw, lastPage);
  }

  /// The starting char offset of 0-based [page]: `page * pageSize`.
  ///
  /// The inverse used to scroll to / round-trip a page; `pageForOffset` of the
  /// result returns [page] for any in-range page (TC-R2-PAGE-007). A negative
  /// page clamps to offset 0.
  static int offsetForPage(int page) => page <= 0 ? 0 : page * pageSize;

  /// Whether a furthest-confirmed [offset] means the book is **finished**:
  /// the offset has reached (or passed) [totalChars] of a non-empty book.
  ///
  /// This is the tail-safe "finished" rule r7 commits against — it does NOT rely
  /// on `floor`/`ceil` coinciding at the last page (C3/L6 / TC-R2-PAGE-010).
  static bool isFinishedAtOffset(int offset, {required int totalChars}) =>
      totalChars > 0 && offset >= totalChars;
}
