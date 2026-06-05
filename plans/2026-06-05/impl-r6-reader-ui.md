---
name: impl-r6-reader-ui
status: ongoing
created: 2026-06-05
parent: sp-r6-reader-ui
---

## Micro-plan: continuous-scroll FB2 reader

> Render `Fb2Document` (r2) as native Flutter text/images per the design spec.
> Owns: rendering, reading settings + tokens, the tap-to-reveal overlay, TOC nav,
> isolate parsing, lazy image decode, and **bookmark persist/restore**. It EXPOSES
> a clean seam (visible-page-change notifications incl. `isJump`, current char
> offset) that **r7** attaches the dwell tracker + exit-commit + dialog to. Do NOT
> implement confirmed-progress / dwell / exit-commit / reset here — that's r7.

## What to read first
- `plans/2026-06-05/design-spec-fb2-reader.md` (Parts B, C, E — THE visual + token spec)
- `lib/core/fb2/{fb2_document,fb2_parser,synthetic_pages}.dart` (r2 — node types, `binaries`, `coverId`, `totalChars`, `pageForOffset/offsetForPage`)
- `lib/core/database/daos/reader_settings_dao.dart` (r1 — `effectiveFor`/`watchEffectiveFor`, field-level merge, `Books.bookmarkOffset`)
- `lib/features/books/data/book_file_store.dart` (r3 — `resolve`/`readBytes`, `BookFileMissingFailure`)
- `lib/app/router.dart`, `lib/core/theme/*`, `plans/2026-06-05/test-specs.md` (sp-r6 TCs); parent Eng C7 (isolate timeout + lazy decode/OOM) + AC-PERF

## What to create new
- `lib/core/theme/reading_theme.dart` (+ export from the `theme.dart` barrel) — implement EXACTLY the design spec's tokens: `ReadingPalette{paper,sepia,night}`, `ReadingFontFamily{serif,sans}`, `ReadingFontSizeStep{xs..xxl}`, the `ReadingThemeColors` `ThemeExtension` (paper/sepia/night instances, given hex), `ReadingTokens` (families, 6-step size table, titleScale, defaults), `ReadingTextStyles.resolve(...)`. No raw literals elsewhere.
- `lib/features/reader/` — `presentation/cubit/reader_cubit.dart` + `reader_state.dart` (Equatable: loading / loaded(doc, settings, currentOffset, currentPage, totalPages, overlayVisible) / error(missingFile vs parseFailed)); `pages/reader_page.dart` (lazy `ListView.builder`/slivers over `doc.nodes`); `widgets/` node renderers (paragraph, heading, image **decoded lazily with `cacheWidth` caps**, epigraph, verse, footnote-marker, degraded table), the **tap-to-reveal overlay** (top + bottom bars, 6 quick actions), reading-settings sheet, TOC sheet.
- Parse seam: parse bytes → `Fb2Document` **in an isolate** (`compute`), with a **timeout → error state** (C7); show the loading state meanwhile.
- Bookmark: restore `Books.bookmarkOffset` on open (jump scroll there); persist it on a **throttled/debounced cadence (~2–5s)** while scrolling (via repo/DAO). Map scroll position ↔ char offset via node `charOffset`s + `SyntheticPages`.
- Seam for r7: `ReaderCubit` surfaces `currentCharOffset`/`currentPage` and emits **visible-page-change notifications carrying an `isJump` flag** (true for TOC/go-to navigation, false for normal scroll). Define the notification shape so r7's pure tracker consumes it.

## What to change in existing code
- `lib/app/router.dart`: add `/reader/:id` (loads the book + file; r5's library opens it).
- DI: register `ReaderCubit` (depends on `BookRepository`/`ReaderSettingsDao`/`BookFileStore` interfaces only — AC-R19). Settings writes go through `ReaderSettingsDao` (global default + per-book override).

## Tests (write per test-specs.md sp-r6, then pass)
Render MVP nodes; isolate parse success + **timeout→error** + missing-file→error (distinct messages, E); settings apply live + persist (global vs per-book merge); overlay toggle on tap + quick actions mutate settings; lazy image decode (decode only on-screen, `cacheWidth` cap); bookmark restore + throttled persist (fake clock); **AC-PERF** — assert lazy structure (builder doesn't build all nodes); large-doc smoke. If true frame-timing can't run headless, assert the lazy-build invariant + leave the device p95 gate to r9, and say so.

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green (new + all prior) · `dart format` idempotent · reader depends only on repo/DAO interfaces · no raw color/size literals (tokens only).
