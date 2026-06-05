// Synthetic reader-event feeder for the pure ReadingTracker (test-specs §4 /
// §2.7.1). Drives a [ReadingTracker] with a deterministic fake clock so dwell
// is exact — no real timers, no wall clock (TC-R7-TRACK-*).
//
// An event is `(offset, dwellMs, isJump)`: the reader arrives at `offset`
// (a char offset) and stays there for `dwellMs` before the *next* event. The
// harness advances its fake clock by each event's dwell and feeds the arrival
// timestamps to `ReadingTracker.onPageChange`, then `settle()`s the last page
// so its dwell is counted (the exit-commit moment).
import 'package:read_log/core/reader/reading_tracker.dart';

/// One synthetic reader event: arrive at [offset] (char offset), dwell there
/// [dwellMs] milliseconds, having reached it by a [isJump] (TOC/go-to) or a
/// normal scroll (default).
class TrackerEvent {
  const TrackerEvent(this.offset, this.dwellMs, {this.isJump = false});

  /// The char offset the reader moved to.
  final int offset;

  /// How long the reader dwelled on [offset] before the next event (ms).
  final int dwellMs;

  /// Whether this move was a navigation jump (so it can confirm only the
  /// bookmark, never confirmed progress — AC-R13).
  final bool isJump;
}

/// Feeds [events] into [tracker] with a fake clock anchored at [start],
/// advancing by each event's `dwellMs`. After the last event the page is
/// [settle]d (the reader stopped there / exited), so its dwell is counted.
///
/// Returns the final fake "now" (handy for an explicit later settle in a test).
DateTime feedEvents(
  ReadingTracker tracker,
  List<TrackerEvent> events, {
  DateTime? start,
}) {
  var now = start ?? DateTime(2026, 6, 5, 9);
  for (final e in events) {
    tracker.onPageChange(e.offset, isJump: e.isJump, at: now);
    now = now.add(Duration(milliseconds: e.dwellMs));
  }
  // The reader stopped on the last page for `dwellMs` then exited — settle it
  // so a long final read is confirmed (the exit-commit moment).
  tracker.settle(now);
  return now;
}
