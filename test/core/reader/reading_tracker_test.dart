// Pure ReadingTracker specs — test-specs §2.7.1 (TC-R7-TRACK-001..009 + PROP).
//
// The tracker is fully deterministic: every event carries an explicit
// timestamp (fed via the fake-clock harness), so dwell is exact with no real
// timer. Positions are char offsets; we map to synthetic pages with
// SyntheticPages where a TC is phrased in pages (pageSize 1500).
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/synthetic_pages.dart';
import 'package:read_log/core/reader/reading_tracker.dart';

import '../../helpers/reader_event_harness.dart';

/// The char offset at the START of synthetic [page] (so a dwell on it confirms
/// exactly that page). `page * pageSize`.
int offsetOfPage(int page) => SyntheticPages.offsetForPage(page);

/// The synthetic page a confirmed/bookmark offset maps to (within a book of
/// [totalChars] chars), for page-phrased assertions.
int pageOf(int offset, {int totalChars = 1000000}) =>
    SyntheticPages.pageForOffset(offset, totalChars: totalChars);

void main() {
  // T = the seeded dwell floor (1500 ms); TCs use 1600 (≥) / 300 (<).
  final t = kReadingDwellFloor.inMilliseconds;

  group('ReadingTracker dwell-floor confirm (TC-R7-TRACK-001/002/008)', () {
    test('TC-R7-TRACK-001: dwell ≥ T on a scrolled page advances confirmed',
        () {
      final tracker = ReadingTracker();
      // Arrive at page 5 by scroll and dwell 1600ms (≥ T).
      feedEvents(tracker, [TrackerEvent(offsetOfPage(5), t + 100)]);

      expect(pageOf(tracker.confirmedOffset), 5);
      expect(tracker.confirmedOffset, offsetOfPage(5));
    });

    test(
        'TC-R7-TRACK-002: dwell < T does NOT advance confirmed; bookmark moves',
        () {
      final tracker = ReadingTracker();
      // Read page 5 (≥ T), then skim page 6 for 300ms (< T) then exit.
      feedEvents(tracker, [
        TrackerEvent(offsetOfPage(5), t + 100),
        TrackerEvent(offsetOfPage(6), 300),
      ]);

      // Confirmed stays at 5 (page 6 was a skim); bookmark moved to 6.
      expect(pageOf(tracker.confirmedOffset), 5);
      expect(pageOf(tracker.bookmarkOffset), 6);
    });

    test('TC-R7-TRACK-008: boundary dwell == T advances (inclusive >=)', () {
      final tracker = ReadingTracker();
      // Dwell EXACTLY T on page 5 by scroll.
      feedEvents(tracker, [TrackerEvent(offsetOfPage(5), t)]);
      expect(
        pageOf(tracker.confirmedOffset),
        5,
        reason: 'dwell == dwellFloor must advance (>= rule)',
      );

      // And one millisecond under T must NOT advance.
      final tracker2 = ReadingTracker();
      feedEvents(tracker2, [
        TrackerEvent(offsetOfPage(5), t - 1),
        // a following event ends page 5's dwell at exactly T-1 (< T).
        TrackerEvent(offsetOfPage(6), 5000, isJump: true),
      ]);
      expect(
        tracker2.confirmedOffset,
        0,
        reason: 'dwell of T-1 (< floor) must not advance',
      );
    });
  });

  group('ReadingTracker jumps move bookmark only (TC-R7-TRACK-003/006)', () {
    test('TC-R7-TRACK-003: a jump landing never advances confirmed', () {
      final tracker = ReadingTracker();
      // TOC jump to page 40 and sit there a long time — still not confirmed.
      feedEvents(tracker, [TrackerEvent(offsetOfPage(40), 5000, isJump: true)]);

      expect(tracker.confirmedOffset, 0, reason: 'jump landing is navigation');
      expect(pageOf(tracker.bookmarkOffset), 40);
    });

    test('TC-R7-TRACK-006: bookmark always equals the latest position', () {
      final tracker = ReadingTracker();
      feedEvents(tracker, [
        TrackerEvent(offsetOfPage(3), t + 50), // scroll-read p3
        TrackerEvent(offsetOfPage(40), 200, isJump: true), // jump-peek p40
        TrackerEvent(offsetOfPage(4), 200), // scroll back to p4 (peek)
        TrackerEvent(offsetOfPage(41), 100, isJump: true), // jump to p41
      ]);
      // Bookmark = the LAST position fed (p41), peeks/jumps included.
      expect(pageOf(tracker.bookmarkOffset), 41);
      // Confirmed only advanced to p3 (the only ≥T scroll dwell).
      expect(pageOf(tracker.confirmedOffset), 3);
    });

    test(
        'TC-R7-TRACK-010 (BUG D part 2): a forward JUMP breaks contiguity — a '
        'long dwell-read AT the jump landing does NOT confirm across the skipped '
        'gap (confirmed stays at the pre-jump frontier)', () {
      final tracker = ReadingTracker();
      feedEvents(tracker, [
        // Contiguously dwell-read p0..p3 (confirmed advances to p3).
        TrackerEvent(offsetOfPage(1), t + 10),
        TrackerEvent(offsetOfPage(2), t + 10),
        TrackerEvent(offsetOfPage(3), t + 10),
        // JUMP far ahead to p50, then SCROLL one page forward and dwell long.
        // The scroll AT/after the jump landing must NOT confirm — it is reading
        // in the jumped-to region, not contiguous with the confirmed frontier.
        TrackerEvent(offsetOfPage(50), 200, isJump: true), // jump landing
        TrackerEvent(offsetOfPage(51), 5000), // long scroll-read after the jump
      ]);

      // Confirmed must stay at p3 — the jumped-over span (p4..p51) is NOT read.
      expect(
        pageOf(tracker.confirmedOffset),
        3,
        reason:
            'a jump breaks contiguity; reading from a far jump landing must '
            'not confirm across the gap',
      );
      // Bookmark followed the latest position (p51).
      expect(pageOf(tracker.bookmarkOffset), 51);
    });

    test(
        'TC-R7-TRACK-011: after a forward jump, scrolling BACK into the '
        'confirmed+1 band reconnects contiguity (forward reading confirms again)',
        () {
      final tracker = ReadingTracker();
      feedEvents(tracker, [
        TrackerEvent(offsetOfPage(1), t + 10), // confirm p1
        TrackerEvent(offsetOfPage(2), t + 10), // confirm p2
        TrackerEvent(offsetOfPage(50), 200, isJump: true), // jump away (peek)
        // Scroll back down to p3 (== confirmed p2 + 1 page): reconnects, and a
        // dwell confirms it; then keep reading contiguously to p5.
        TrackerEvent(offsetOfPage(3), t + 10),
        TrackerEvent(offsetOfPage(4), t + 10),
        TrackerEvent(offsetOfPage(5), t + 10),
      ]);

      expect(
        pageOf(tracker.confirmedOffset),
        5,
        reason: 'scrolling back into the confirmed+1 band restores contiguous '
            'confirmation',
      );
    });
  });

  group('ReadingTracker monotonic up-only (TC-R7-TRACK-004/005)', () {
    test('TC-R7-TRACK-004: re-read earlier pages never lowers confirmed', () {
      // Seed confirmed at page 30 (as if restored from a prior session).
      final tracker = ReadingTracker(initialConfirmedOffset: offsetOfPage(30));
      // Scroll back to page 10 and dwell long.
      feedEvents(tracker, [TrackerEvent(offsetOfPage(10), 5000)]);

      // Confirmed stays at 30 (monotonic); a re-read adds nothing.
      expect(pageOf(tracker.confirmedOffset), 30);
      // Bookmark follows the actual position back to 10.
      expect(pageOf(tracker.bookmarkOffset), 10);
    });

    test(
        'TC-R7-TRACK-005: a peek ahead is never counted unless dwelled; forward '
        'dwell-reading advances step by step', () {
      final tracker = ReadingTracker(initialConfirmedOffset: offsetOfPage(30));
      feedEvents(tracker, [
        TrackerEvent(offsetOfPage(50), 200), // peek ahead to p50 (short)
        TrackerEvent(offsetOfPage(31), t + 10), // back, dwell-read p31
        TrackerEvent(offsetOfPage(32), t + 10),
        TrackerEvent(offsetOfPage(33), t + 10),
        TrackerEvent(offsetOfPage(34), t + 10),
        TrackerEvent(offsetOfPage(35), t + 10),
      ]);

      // Confirmed advanced 30 → 35 only; the peeked 50 was never confirmed.
      expect(pageOf(tracker.confirmedOffset), 35);
    });
  });

  group('ReadingTracker finished-at-tail (TC-R7-TRACK-007)', () {
    test('TC-R7-TRACK-007: confirmed reaching totalChars reports finished', () {
      const totalChars = 3000; // 2 synthetic pages (pageSize 1500).
      final tracker = ReadingTracker();
      // Dwell-read to the exact end of the book (offset == totalChars).
      feedEvents(tracker, [
        TrackerEvent(1500, t + 10), // page 1 start
        TrackerEvent(totalChars, t + 10), // furthest read == totalChars
      ]);

      expect(tracker.confirmedOffset, totalChars);
      // The tail-safe finished rule (C3) — furthest confirmed reaches the end.
      expect(
        SyntheticPages.isFinishedAtOffset(
          tracker.confirmedOffset,
          totalChars: totalChars,
        ),
        isTrue,
      );
    });
  });

  group('ReadingTracker determinism + invariants (TC-R7-TRACK-PROP-001)', () {
    test('confirmedOffset is non-decreasing for ANY event stream', () {
      final rng = math.Random(7);
      for (var iter = 0; iter < 200; iter++) {
        final tracker = ReadingTracker();
        final n = rng.nextInt(20);
        var prevConfirmed = tracker.confirmedOffset;
        var now = DateTime(2026, 6, 5, 9);
        for (var i = 0; i < n; i++) {
          final offset = rng.nextInt(150000);
          final isJump = rng.nextBool();
          final dwellMs = rng.nextInt(3000);
          tracker.onPageChange(offset, isJump: isJump, at: now);
          now = now.add(Duration(milliseconds: dwellMs));
          tracker.settle(now);
          expect(
            tracker.confirmedOffset,
            greaterThanOrEqualTo(prevConfirmed),
            reason: 'confirmed must never decrement',
          );
          prevConfirmed = tracker.confirmedOffset;
        }
      }
    });

    test('settle is idempotent at a fixed instant (no double-count drift)', () {
      final tracker = ReadingTracker();
      tracker.onPageChange(
        offsetOfPage(5),
        isJump: false,
        at: DateTime(2026, 6, 5, 9),
      );
      final at = DateTime(2026, 6, 5, 9, 0, 2); // 2s later (≥ T)
      tracker.settle(at);
      final first = tracker.confirmedOffset;
      tracker.settle(at); // same instant — no further advance
      tracker.settle(at);
      expect(tracker.confirmedOffset, first);
      expect(pageOf(first), 5);
    });
  });

  group('ReadingTracker purity (TC-R7-TRACK-009)', () {
    test('reading_tracker.dart imports no Flutter / Drift / dart:io', () {
      final src =
          File('lib/core/reader/reading_tracker.dart').readAsStringSync();
      final banned = RegExp(
        r'''import\s+['"](package:(flutter|drift)/|dart:io)''',
      );
      expect(
        banned.hasMatch(src),
        isFalse,
        reason: 'the tracker must stay framework-free / deterministic',
      );
      // No hidden wall clock in actual CODE (strip comment lines first so the
      // docstring's "no hidden `DateTime.now()`" prose isn't a false positive).
      final code = src
          .split('\n')
          .where((l) => !l.trimLeft().startsWith('///'))
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(
        code.contains('DateTime.now('),
        isFalse,
        reason: 'all timestamps are injected (fake-clock testable)',
      );
    });
  });
}
