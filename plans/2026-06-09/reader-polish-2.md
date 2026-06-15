---
name: reader-polish-2
status: done
created: 2026-06-09
parent: reader-fixes
---

# ReadLog — Reader polish round 2 (immersive, margins, nav-bar color)

## Goal
Five owner comments after testing the reader-fixes APK, all reading-mode chrome/layout:
1. **No system bars at all in reading mode** — tapping to show the controls currently
   makes the status bar + nav buttons reappear; they must stay hidden.
2. **Bad open transition** — entering a book, the nav buttons collapse *before* the
   book opens; immersive should be scoped to the reader without the pre-open flash.
3. **Reader side margins** — there are blank left/right gutters; the user should
   control this, and the **default is no side margin** (edge-to-edge text).
4 + 5. **Night-mode nav bar** — the Android navigation-bar buttons render **white**
   on this app in dark mode; on other apps they're dark. Fix app-wide (non-reader
   screens): the system nav bar must follow the theme brightness.

## Decisions (made by architect; owner can redirect)
- **Margin control:** a `ReadingMargin { none, small, medium, large }` enum, surfaced
  as a `SegmentedButton` in reader settings (matches the palette/family/orientation
  controls). **Default `none` = 0 horizontal padding** (per the explicit ask).
  Persisted per-book + global default like every other reader setting → needs one
  **additive `ReaderSettings` column** → **schema v3 → v4** migration.
- **Immersive:** keep `SystemUiMode.immersiveSticky` for the whole reader session,
  including while the controls overlay is up (the overlay's own top/bottom bars are
  app chrome, not system bars). Restore `edgeToEdge` on reader exit (`dispose`).
- **Nav-bar color:** drive `systemNavigationBarColor` + `systemNavigationBarIconBrightness`
  (and status-bar icon brightness) from the active `ThemeData.brightness` app-wide,
  so dark mode → dark nav bar + light icons, light mode → light nav bar + dark icons.

## Inline review (streamlined for a polish round)
Presentation + theming + one **additive** column migration — no engine/contract/
domain changes, AC-NF5 single-math invariant untouched, backup snapshot is generic
(the new column flows through; confirm the schema-coverage guard TC-R8-SNAP-004).
The migration follows the documented `Adding a Drift migration` recipe (nullable/
default add — the lowest-risk kind) + a v3-fixture test. Given the small scope and
the owner's velocity, the standalone CEO/Eng plan-reviews are **skipped**; the
**pre-landing review at the end is the gate** (it will scrutinise the migration +
the system-UI changes). Owner can request the full review if desired.

## Acceptance Criteria
| ID | Criterion | Test |
|----|-----------|------|
| AC-P1 | In reading mode the status bar AND nav bar are hidden, and STAY hidden when the controls overlay is shown/hidden (no reappearance on tap). | TC-IMM-* (widget: overlay toggle never calls `edgeToEdge`) |
| AC-P2 | Immersive is scoped to the reader: on exit the app returns to `edgeToEdge`; entering should not flash the bars before the page (best-effort, device-tuned). | TC-IMM-EXIT-* + device check |
| AC-P3 | Reader has a **margin** control (None/Small/Medium/Large) in settings; it changes the body's horizontal padding live and persists (per-book + global default). | TC-MARGIN-* |
| AC-P4 | **Default margin = None** → no left/right gutter (0 horizontal padding) for a fresh/global-default book. | TC-MARGIN-DEFAULT |
| AC-P5 | App-wide (non-reader): in dark mode the system nav bar is dark with light icons; in light mode light with dark icons. The reader stays fully immersive. | TC-NAVBAR-* (overlay-style assertion) |
| AC-P6 | Schema migration v3→v4 is additive + non-destructive (existing per-book/global settings rows survive; `readingMargin` defaults to `none`). | TC-MIG-V3V4-* (v3 fixture) |
| AC-NF | analyze 0 · format idempotent · full suite green · AC-NF5 grep guards green · backup schema-coverage guard green · `build_runner` regenerated committed `.g.dart`. | CI |

## Tasks

### Task A — Full immersive reading mode (comments 1 + 2)
**Agent:** flutter-developer → flutter-tester. **Files:** `lib/features/reader/presentation/pages/reader_page.dart`.
- Remove the "restore bars while overlay shows" logic in `onImmersive` (lines ~253-264):
  keep `immersiveSticky` for the entire loaded session regardless of `overlayVisible`.
  Apply immersive once on load and re-assert it after the overlay toggles (sticky mode
  can transiently reveal bars on a swipe — re-assert on overlay change so they re-hide).
- Keep `_exitImmersive()` (→ `edgeToEdge`) in `dispose` so the rest of the app is normal.
- For the open-flash (#2): apply immersive as early as is safe (and re-assert post-first-
  frame); document that fully eliminating the OS transition flash is device-tuned (AC-P2
  best-effort + owner device check). Don't regress the orientation `setPreferredOrientations`.
- Tests: TC-IMM-* (toggling the overlay never switches to `edgeToEdge`; dispose restores it).

### Task B — User-controlled reading side margins (comment 3) — schema v4
**Agent:** flutter-developer → flutter-tester.
- `lib/core/database/tables.dart` — add `readingMargin` TEXT (default `'none'`) to `ReaderSettings`.
- `lib/core/database/app_database.dart` — bump `schemaVersion` **3 → 4**; add `if (from < 4) { m.addColumn(readerSettings, readerSettings.readingMargin); }` to `onUpgrade` (leave the `from<2`/`from<3` steps intact; keep `beforeOpen` FK pragma).
- `fvm dart run build_runner build --delete-conflicting-outputs` (regenerate committed `.g.dart`).
- `lib/features/reader/domain/reader_settings.dart` — add `enum ReadingMargin { none, small, medium, large }` (+ a `withMargin` and the field, copyWith/props; default `none`).
- `lib/features/reader/domain/reader_settings_codec.dart` — encode/decode `readingMargin` ⇄ the token (`'none'`/`'small'`/`'medium'`/`'large'`; unknown → `none`). Mirror the orientation token style.
- `lib/features/reader/data/reader_settings_store_impl.dart` — thread the new field through the companion (it builds the Drift companion from `ReaderSettingsFields`).
- `lib/features/reader/presentation/cubit/reader_cubit.dart` — `setMargin(ReadingMargin)` (per-book persist via `_mutate`).
- `lib/features/reader/presentation/pages/reader_page.dart` — derive the list's **horizontal** padding from `settings.readingMargin` (none→0, small→`AppSpacing.md`, medium→`AppSpacing.lg`, large→`AppSpacing.xl`); keep the **vertical** padding + the `kReaderContentMaxWidth` cap (line-length safety on wide/landscape).
- `lib/features/reader/presentation/widgets/reading_settings_sheet.dart` — a `SegmentedButton<ReadingMargin>` ("Margins": None/Small/Medium/Large) → `cubit.setMargin(...)`.
- Tests: TC-MARGIN-* (sheet changes padding live + persists), TC-MARGIN-DEFAULT (global default = none = 0 horizontal), TC-MIG-V3V4-* (a v3 fixture — follow `test/helpers/v2_schema.dart` pattern — opens at v4, `readingMargin` defaults `none`, existing rows survive), extend `reader_settings_store_test.dart` (margin round-trip + legacy/unknown→none). Confirm backup schema-coverage guard (TC-R8-SNAP-004) still passes (new column auto-snapshotted).

### Task C — Correct system nav-bar color in dark mode, app-wide (comments 4 + 5)
**Agent:** flutter-developer (designer sign-off on the exact tokens). **Files:** `lib/app/app.dart` (and/or `core/theme/*`, `home_shell.dart`).
- Set `systemNavigationBarColor` + `systemNavigationBarIconBrightness` + `systemNavigationBarDividerColor` and status-bar icon brightness from the active `Theme.brightness` (dark → dark surface + light icons; light → light surface + dark icons). Prefer an app-level `AnnotatedRegion<SystemUiOverlayStyle>` / `AppBar.systemOverlayStyle` keyed to brightness, or `SystemChrome.setSystemUIOverlayStyle` synced to theme — tokens from `core/theme`, no raw colors.
- Must NOT fight the reader (the reader owns its own immersive + `AnnotatedRegion`); scope this to the home shell / non-reader routes.
- Tests: TC-NAVBAR-* (the home shell exposes the brightness-correct `SystemUiOverlayStyle` in dark and light — assert via the rendered `AnnotatedRegion`/overlay-style).

## Inter-module impact
- **Schema v3 → v4** (additive column only). Migration test required (v3 fixture). No domain/engine change; AC-NF5 holds. Backup snapshot is generic (no backup-code change; just confirm the coverage guard).
- Task A/B both touch `reader_page.dart` → ONE agent owns them. Task C is disjoint (app/theme) → may run in parallel.

## Result (2026-06-09) — DONE · pre-landing review: SHIP

All 3 tasks implemented; gates **independently re-run** by the reviewer:
`analyze` 0 · **full suite 801 passed** · `dart format` idempotent · `build_runner`
regenerated (`app_database.g.dart`) · backup schema-coverage guard green · AC-NF5
intact · TC-NAV-* / TC-ORIENT-* no regression.

**Pre-landing review** (agent `ad8c4d7af3d5a7e67`): **SHIP, 0 blockers.** 3 informational
notes: (1) the uncommitted tree bundles reader-fixes + polish-2 → **split into two
commits when landing**; (2) the per-build immersive re-assert post-frame callback is
intentional + leak-free; (3) optional cubit-level `setMargin` test (already covered
transitively via the widget + store tests).

**Migration v3→v4** verified sound across every path (fresh `onCreate` / v1→v4 / v2→v4 /
v3→v4) via the `_columnExists` guard + frozen `v3_schema.dart` fixture — non-destructive
(existing global + per-book rows survive, `reading_margin` backfills `none`).

**Implementation agents:** Task A+B `add0c9029910acbbc`; Task C `ab31c9a1c9b873c95`.

**Device-only checks still owed (owner):** open-transition flash (#2, AC-P2 best-effort) ·
dark-mode nav-bar visual (#4/5) · plus the carried-over AC-NF4 reader perf gate.

DB schema now **v4**; backup envelope unchanged (generic snapshot now tags schemaVersion 4).
Not committed — awaiting owner on-device sign-off.
