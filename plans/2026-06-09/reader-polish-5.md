---
name: reader-polish-5
status: done
created: 2026-06-09
parent: reader-polish-4
---

# ReadLog — Reader polish round 5 (distinct margin steps, orientation hand-off flash)

## Fix A — Make Small/Medium/Large margins visibly distinct (DECIDED)
`horizontalPaddingForMargin` maps small/medium/large to `AppSpacing.md/lg/xl` (~12/16/24 px) —
too close to tell apart, and on a phone the `kReaderContentMaxWidth` cap is a no-op so only that
padding differentiates. Make the steps clearly distinct (roughly doubling), e.g. small→`AppSpacing.lg`,
medium→`AppSpacing.xxl`, large→`AppSpacing.xxl * 2` (verify visibly different text widths on a phone);
`none → 0` unchanged. Update the margin test's expected values.

## Fix B — Kill the landscape flash on returning home (owner chose **Option B — follow system**)
Returning from a forced-landscape reader, the home screen paints landscape, then rotates to portrait,
because the orientation reset is in the reader's `dispose` (runs after the back-transition reveals home).
The flash must be removed by resetting BEFORE the home renders. Owner chooses the main-screen policy:
- **Option A (portrait-only main):** the app is portrait except the reader. main.dart sets
  `setPreferredOrientations([portraitUp, portraitDown])` at startup; the reader's `_applyOrientation`
  overrides while active; the reader's EXIT restores the portrait default. Deterministic, zero flash;
  the reader still rotates (Auto/Portrait/Landscape). (Recommended — matches "show home in normal orientation".)
- **Option B (follow system):** main follows the system; reset orientation to `[]` at **back-press**
  (start of the exit sequence, before `context.pop`) rather than in `dispose`, so the OS reverts while
  the reader is still on top. Honors "whatever system is", but a brief rotation on hand-off may remain
  (OS rotation is async).

(Implementation of Fix B follows the chosen option; both edit `reader_page.dart` exit handling, Option A
also `main.dart`.)

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-S1 | Margins None/Small/Medium/Large produce visibly distinct horizontal insets on a phone. |
| AC-S2 | Returning from a landscape reading session, the home screen does not flash landscape (per the chosen policy). |
| AC-NF | analyze 0 · format idempotent · full suite green · no regression. |

## Notes
Presentation/system-UI only. Device-visual (margins steps + orientation hand-off) — owner confirms.
