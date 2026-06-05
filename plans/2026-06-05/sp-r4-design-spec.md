---
name: sp-r4-design-spec
status: complete
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Design specs (tokens-only, M3, minimalist) for (a) the **bookshelf cover-card**
library and (b) the **reader UI + controls overlay**. Owned by the **designer
agent**; precedes frontend work (sp-r5/sp-r6).

## What to read first
- [ ] `lib/core/theme/*` (tokens, spacing, typography, light/dark)
- [ ] `lib/core/widgets/*` (StatTile, EmptyState, ProgressBar, confirmDestructive)
- [ ] current `book_tile.dart`, `books_list_page.dart` (what cover-cards replace)
- [ ] reference: `Screenshot_2026-06-04-…uhabits.jpg` for the app's visual register

## What to create new (specs, not code)
- **Bookshelf cover-card**: cover image + title/author + progress affordance;
  grid vs list; placeholder when no cover; 3-shelf tab layout
  (Reading / Not started / Finished); empty states. Keep minimalist.
- **Reader screen**: continuous-scroll text canvas; immersive by default;
  **tap-center → toggle overlay** (top: back/title/settings; bottom: progress +
  quick actions). Quick actions: **day/night, font size ±, serif↔sans**, TOC,
  orientation lock. Recommend overlay over hidden per-zone gestures
  (discoverability).
- **Reading themes**: day/night reading palettes from existing tokens (no raw
  literals); type scale for serif & sans.
- **Reset-progress** + **save/keep-on-exit** dialogs (reuse `confirmDestructive`
  style).

## Inter-module impact
- sp-r5 and sp-r6 implement against these specs; sp-r1 stores the settings the
  controls toggle.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R5 | Cover-card + 3-shelf layout specified, minimalist, tokens-only. |
| AC-R9 | Tap-to-reveal overlay + quick-action set specified. |
| — | Day/night reading palettes + serif/sans type scales defined in tokens. |
