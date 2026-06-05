---
name: sp-r6-reader-ui
status: done
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
The **continuous-scroll FB2 reader**: render `Fb2Document` as native Flutter
text/images, with the **controls overlay** and **reading settings** (font
size/family, day/night, orientation lock) from the design spec.

## What to read first
- [ ] sp-r2 (`Fb2Document`, synthetic pages), sp-r4 (reader spec), sp-r1 (settings)
- [ ] `lib/core/theme/*`; `lib/app/router.dart` (reader route)

## What to create new
- `features/reader/` feature (presentation/domain): `ReaderPage` with a lazy
  scrollable (`CustomScrollView`/`ListView.builder`) building nodes on demand;
  **parse off the UI thread** (isolate/compute) with a loading state.
- `ReaderCubit` (Equatable state): document load, settings, current scroll
  offset → synthetic page, TOC navigation, overlay visibility.
- Node widgets: paragraph, heading, image (decode FB2 binary), epigraph.
- Controls overlay (tap-to-reveal): day/night, font ±, serif/sans, TOC,
  orientation lock; writes settings via sp-r1 store (global + per-book override).
- TOC drawer/sheet → jump (a **navigation jump**, not reading — feeds sp-r7).

## What to change in existing code
- `router.dart`: add `/reader/:id`; `home_shell`/library opens it.
- `pubspec.yaml`: none beyond r2 (`xml`) unless a font asset is added.

## Inter-module impact
- sp-r7 consumes scroll offset + jump events for progress/bookmark logic.
- Performance: lazy build + isolate parse to avoid jank on large books.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R7 | MVP nodes render in continuous scroll; large book stays smooth (lazy + isolate). |
| AC-R8 | Settings apply live and persist (global + per-book). |
| AC-R9 | Tap toggles overlay with the spec's quick actions. |
| AC-R19 | Reader depends on repository interfaces only. |
