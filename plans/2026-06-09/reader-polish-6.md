---
name: reader-polish-6
status: done
created: 2026-06-09
parent: reader-polish-5
---

# ReadLog — Reader polish round 6 (proportional margins; drop the 680 cap)

## Problem
Margins still feel wrong **in landscape**: Small is already big, Medium/Large barely differ.
Root cause: for non-None margins the reader still wraps content in
`ConstrainedBox(maxWidth: kReaderContentMaxWidth /*680*/)`. In landscape the screen is wider
than 680, so any non-None margin snaps the column to 680 + centres it → a large fixed base
gutter (~100+ px/side), and the 16/32/64 px padding steps are tiny relative to it. The fixed
680 cap fights the margin control.

## Fix — proportional margins, no fixed max-width cap
- Replace the fixed-px `horizontalPaddingForMargin(ReadingMargin)` with a **proportional**
  model: a pure `readingMarginFraction(ReadingMargin) → double` returning the per-side fraction
  of the available width — **none 0.0, small 0.04, medium 0.10, large 0.18** (tune for clearly
  distinct, genuinely-small-at-small steps; ~doubling progression). In `reader_page.dart` compute
  the horizontal padding as `availableWidth * fraction` using a `LayoutBuilder` (or
  `MediaQuery.sizeOf(context).width`) so it scales with portrait/landscape.
- **Remove the `kReaderContentMaxWidth` `ConstrainedBox` cap** from the reader content — the
  margin setting is now the sole horizontal-width control (None = true full width, as the owner
  asked; larger margins give progressively narrower columns on any screen). Remove the now-unused
  `kReaderContentMaxWidth` constant (or leave a deprecation note if referenced elsewhere).
- Vertical padding (`AppSpacing.xl`) unchanged.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-T1 | None/Small/Medium/Large produce clearly distinct, proportional per-side insets in BOTH portrait and landscape; Small is genuinely small (no big base gutter). |
| AC-T2 | None = full width (0 inset) on every screen size; no fixed 680 cap remains. |
| AC-NF | analyze 0 · format idempotent · full suite green · no regression. |

## Tests
- Replace the fixed-value margin assertions: TC-MARGIN-PURE (now asserts the fractions
  0/0.04/0.10/0.18, strictly increasing), TC-MARGIN-FULLWIDTH/DEFAULT (None → fraction 0 / no
  ConstrainedBox cap; the prior `kReaderContentMaxWidth` assertions are replaced — there is no
  cap now), TC-MARGIN-LIVE (changing the setting changes the proportional inset live).
- Device-visual — owner confirms the steps look right in landscape.

## Notes
Layout-only; no schema/engine change. Honors the owner's "I should control the margins / no empty
space by default" intent by making the margin setting the single, screen-proportional width control.
