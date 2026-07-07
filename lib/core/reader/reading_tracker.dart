/// The pure, framework-free **reading tracker** (sp-r7).
///
/// It consumes the reader's visible-page-change events — each a `(charOffset,
/// isJump, timestamp)` triple — and maintains two decoupled positions:
///
///  * **[confirmedOffset]** — the furthest *read* char offset. It is
///    **monotonic up-only** (never decrements — AC-R11) and advances a page
///    only when that page was **dwelled on for at least [dwellFloor]** AND it
///    was reached by a **contiguous scroll**, not a jump landing (AC-R12 /
///    AC-R13). It drives stats on exit-commit.
///  * **[bookmarkOffset]** — the **latest** position the reader was at,
///    including peeks and jumps (AC-R13). It is *not* monotonic; it always
///    equals the most recent event's offset. It drives "reopen here".
///
/// **Purity (AC-R19 / TC-R7-TRACK-009).** No Flutter / Drift / `dart:io`
/// import and no hidden `DateTime.now()`: the caller passes the timestamp of
/// every event (the cubit reads it from its injected clock), so the tracker is
/// fully deterministic and unit-testable with a fake clock. It performs no
/// offset→page math itself (that is `SyntheticPages`' single home) — it tracks
/// raw char offsets, the device-independent position unit (C4/L7).
///
/// ### Dwell model (how "read" is decided)
/// A page (the position of an event) is only *candidate-confirmed* once enough
/// reading time has accrued on it. Dwell on an event's position is the elapsed
/// time **until the next event** (the reader moved on) — or, for the position
/// the reader is currently sitting on, the time until [settle] is called (on
/// exit / background). So:
///
///  * scroll to offset X at t0, then scroll away at t0+1600ms ⇒ X dwelled
///    1600ms ⇒ if `1600 >= dwellFloor` and X arrived by scroll, confirmed
///    advances to X;
///  * skim through offset Y (next event 300ms later) ⇒ Y dwelled 300ms ⇒
///    `< dwellFloor` ⇒ confirmed unchanged (Y was a peek);
///  * a **jump** to offset Z never confirms Z no matter how long it is
///    dwelled — a jump landing is navigation, not reading (AC-R13). (Reading
///    *forward by scroll* from Z can still confirm later positions.)
///
/// The boundary is **inclusive**: `dwell >= dwellFloor` advances
/// (TC-R7-TRACK-008).
///
/// ### Jump breaks contiguity (the BUG-D part-2 invariant)
/// Confirmed advances only by **contiguous reading from its own frontier** — a
/// **jump** that lands *above* the confirmed frontier disconnects the reader
/// from that frontier, so reading forward *from the far jump landing* must NOT
/// confirm across the skipped span (else a go-to-page / bookmark jump silently
/// counts the jumped-over pages as read — TC-R7-TRACK-010). The contiguity break
/// is *cleared* once the reader scrolls back **into the `confirmed + pageSize`
/// band** (they reconnected with the frontier — TC-R7-TRACK-011); from there
/// forward dwell-reading confirms again, page by page.
library;

import '../fb2/synthetic_pages.dart';

/// The default reading **dwell floor**: a page must be on screen at least this
/// long before it counts as *read* (peek-prevention — AC-R12 / L1).
///
/// A **tunable named constant** (sp-r7 seeds it ≈ 1.5 s). Raising it makes the
/// tracker stricter about what counts as reading; it never affects stored
/// positions (those are char offsets), only what gets *confirmed*.
const Duration kReadingDwellFloor = Duration(milliseconds: 1500);

/// The **contiguity reconnection band** (chars): after a forward jump breaks
/// contiguity, a scroll back to within this many chars *above* the confirmed
/// frontier is treated as the reader rejoining the frontier (so forward reading
/// confirms again — TC-R7-TRACK-011). Seeded to one synthetic page so it tracks
/// the page granularity progress is committed in, without the tracker itself
/// doing any offset→page math (that stays `SyntheticPages`' single home — the
/// value is injected, not computed here). A jump above `confirmed + this` stays
/// disconnected (the jumped-over span is never confirmed — TC-R7-TRACK-010).
///
/// **Locked to [SyntheticPages.pageSize]** so "one synthetic page" stays one page
/// if the page size is ever retuned (it was 1500 → 2285 on 2026-06-16) — the band
/// must track the granularity progress is committed in, or a one-page contiguous
/// scroll would exceed the band and never reconnect.
const int kContiguityBand = SyntheticPages.pageSize;

/// Maintains monotonic confirmed reading progress + a latest-position bookmark
/// from a stream of page-change events. Pure + deterministic (inject the
/// timestamp of every event; no wall clock). See the library docs for the
/// dwell/jump rules and the inclusive `>= dwellFloor` boundary.
class ReadingTracker {
  /// Creates a tracker seeded at [initialConfirmedOffset] (the persisted
  /// confirmed progress restored on open — so re-reading earlier pages can
  /// never *lower* it; AC-R11) and [initialBookmarkOffset] (the restored
  /// resume position). Both default to the start of the book.
  ///
  /// [dwellFloor] is the per-page reading threshold (defaults to
  /// [kReadingDwellFloor]).
  ReadingTracker({
    int initialConfirmedOffset = 0,
    int initialBookmarkOffset = 0,
    this.dwellFloor = kReadingDwellFloor,
    this.contiguityBand = kContiguityBand,
  })  : _confirmedOffset =
            initialConfirmedOffset < 0 ? 0 : initialConfirmedOffset,
        _bookmarkOffset = initialBookmarkOffset < 0 ? 0 : initialBookmarkOffset;

  /// The minimum dwell for a scrolled-to page to count as *read*.
  final Duration dwellFloor;

  /// The char band above the confirmed frontier within which a scroll is
  /// "contiguous" with that frontier (see [kContiguityBand]). A forward jump
  /// landing beyond `confirmedOffset + contiguityBand` disconnects the reader
  /// from the frontier until they scroll back into the band.
  final int contiguityBand;

  int _confirmedOffset;
  int _bookmarkOffset;

  /// The position the reader currently sits on (the pending dwell candidate),
  /// or `null` before the first event. `null` ⇒ nothing to settle.
  int? _pendingOffset;

  /// Whether [_pendingOffset] was reached by a contiguous scroll (eligible to
  /// confirm) rather than a jump landing (never eligible).
  bool _pendingByScroll = false;

  /// Whether contiguity with the confirmed frontier is currently **broken** by a
  /// forward jump (a jump that landed above `confirmed + contiguityBand`). While
  /// broken, a scroll cannot confirm — reading is happening in a jumped-to region
  /// disconnected from the confirmed frontier, so it must not count across the
  /// skipped gap (BUG D part 2 / TC-R7-TRACK-010). Cleared when the reader scrolls
  /// back into the `confirmed + contiguityBand` band (TC-R7-TRACK-011).
  bool _contiguityBroken = false;

  /// The timestamp the reader arrived at [_pendingOffset] (dwell start).
  DateTime? _pendingSince;

  /// The furthest confirmed *read* char offset (monotonic up-only; AC-R11).
  int get confirmedOffset => _confirmedOffset;

  /// The latest position the reader was at (incl. peeks/jumps; AC-R13).
  int get bookmarkOffset => _bookmarkOffset;

  /// Records a page-change event: the reader is now at [charOffset] as of [at].
  ///
  /// [isJump] true means a TOC/go-to navigation landing — it moves the bookmark
  /// but the landed page can never become confirmed (AC-R13). A normal scroll
  /// (`isJump == false`) makes the page eligible to confirm once it has been
  /// dwelled on ≥ [dwellFloor].
  ///
  /// Order of [at] timestamps must be non-decreasing (the cubit feeds them from
  /// a monotonic clock); a non-positive elapsed since the previous event yields
  /// zero dwell (no confirm), never a negative dwell.
  void onPageChange(
    int charOffset, {
    required bool isJump,
    required DateTime at,
  }) {
    final offset = charOffset < 0 ? 0 : charOffset;

    // Settle the dwell that just ended on the previous page, using this event's
    // timestamp as the moment the reader moved on.
    _settlePending(at);

    // The bookmark is always the latest position (peeks + jumps included).
    _bookmarkOffset = offset;

    // Maintain the contiguity-break flag (BUG D part 2):
    //  * a forward JUMP above the `confirmed + contiguityBand` band disconnects
    //    the reader from the confirmed frontier (reading from there must not
    //    confirm across the skipped gap);
    //  * any move (scroll OR jump) back INTO the band reconnects — the reader is
    //    adjacent to the frontier again, so forward reading can confirm.
    //
    // CALLER INVARIANT (the reason a *scroll* never needs its own break check):
    // a non-jump `onPageChange` event MUST be emitted per **visible-page change**
    // — the cubit's `onScrollOffset` fires once each time the TOP-VISIBLE node
    // changes (one node's `charOffset` per event), so a contiguous scroll steps
    // the offset forward by at most ~one page per event, never a multi-page leap.
    // Given `contiguityBand` is one synthetic page, a non-jump event therefore
    // can never land beyond `confirmed + band` while still adjacent to the
    // frontier: each scroll event re-enters the band, keeps it cleared, and lets
    // the dwell rule advance the frontier page by page. Only a JUMP can vault
    // past the band in a single event — which is exactly the case the `isJump`
    // branch catches. If that emission cadence ever changes (e.g. a scroll event
    // could skip multiple pages at once), this gate would silently over-confirm
    // the skipped span — re-derive it before changing how scroll events fire.
    final withinBand = offset <= _confirmedOffset + contiguityBand;
    if (withinBand) {
      _contiguityBroken = false;
    } else if (isJump) {
      _contiguityBroken = true;
    }
    // (A *scroll* beyond the band does not, by itself, break contiguity — a long
    // single scroll from the frontier is contiguous reading; only a jump leaps.
    // Per the caller invariant above, a scroll event cannot actually land beyond
    // the band, so this `else if` only ever fires for a real jump.)

    // Begin a fresh dwell on the new position. A jump landing is never eligible
    // to confirm; a scroll landing is.
    _pendingOffset = offset;
    _pendingByScroll = !isJump;
    _pendingSince = at;
  }

  /// Settles the dwell on the page the reader is **currently** sitting on, as
  /// of [at] — call on reader exit / background so a long final read counts.
  ///
  /// Idempotent within an instant: after settling, the pending page's dwell
  /// clock restarts at [at], so a second [settle] at the same instant adds no
  /// further dwell (no double count).
  void settle(DateTime at) => _settlePending(at, restartFrom: at);

  void _settlePending(DateTime at, {DateTime? restartFrom}) {
    final pending = _pendingOffset;
    final since = _pendingSince;
    if (pending == null || since == null) return;

    final dwell = at.difference(since);
    if (_pendingByScroll &&
        !_contiguityBroken &&
        dwell >= dwellFloor &&
        pending > _confirmedOffset) {
      // Monotonic up-only: only advance, never lower (AC-R11). Gated by
      // contiguity so reading from a far jump landing can't leap the confirmed
      // frontier across the skipped span (BUG D part 2 / TC-R7-TRACK-010).
      _confirmedOffset = pending;
    }

    // Restart the dwell clock so the same page isn't re-counted on the next
    // settle/event (it must be dwelled *again* from here to re-confirm — which
    // is a no-op anyway since it's already confirmed).
    _pendingSince = restartFrom ?? at;
  }
}
